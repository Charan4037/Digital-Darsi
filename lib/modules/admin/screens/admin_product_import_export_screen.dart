import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/api/admin_api_service.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/media_scanner.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_categories_screen.dart' show showCategoryPicker;
import 'admin_vendors_screen.dart' show showVendorPicker;

const String _xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Bulk product management via Excel — export what the filters below match,
/// download a blank template to fill by hand, or upload a filled file to
/// create/update products in bulk. The server imports in batches of 50 rows
/// (see ProductImportExportService), so a bad row — or even a whole failed
/// batch — never blocks the rest of a large file; every row's outcome comes
/// back individually in [_importResult].
class AdminProductImportExportScreen extends StatefulWidget {
  const AdminProductImportExportScreen({super.key});

  @override
  State<AdminProductImportExportScreen> createState() => _AdminProductImportExportScreenState();
}

class _AdminProductImportExportScreenState extends State<AdminProductImportExportScreen> {
  final _api = AdminApiService();

  // Export filters — same shape as the Products list screen's filter bar,
  // so "export what I'm looking at there" always matches.
  String _search = '';
  String _filter = 'All';
  List<AdminCategory> _categories = [];
  int? _categoryId;
  String? _categoryName;
  String? _vendorName;
  Timer? _debounce;
  int? _matchingCount;
  bool _countLoading = false;
  bool _exporting = false;
  bool _downloadingTemplate = false;

  File? _pickedFile;
  bool _importing = false;
  AdminImportResult? _importResult;

  bool _canWrite = false;

  static const _filterValues = {
    'In Stock': 'inStock',
    'Out of Stock': 'outOfStock',
    'Active': 'active',
    'Inactive': 'inactive',
  };

  @override
  void initState() {
    super.initState();
    _refreshCount();
    _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds).then((v) {
      if (mounted) setState(() => _categories = v);
    }).catchError((_) {});
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['global_products']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _refreshCount() async {
    setState(() => _countLoading = true);
    try {
      final result = await _api.getProducts(
        page: 1,
        limit: 1,
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
        categoryId: _categoryId,
        vendorName: _vendorName,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _matchingCount = result.meta.total;
        _countLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _matchingCount = null;
        _countLoading = false;
      });
    }
  }

  void _onSearchChanged(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _refreshCount);
  }

  Future<void> _pickCategory() async {
    final result = await showCategoryPicker(
      context,
      categories: _categories,
      allowTopLevel: false,
      title: 'Filter by Category',
    );
    if (result == null) return;
    setState(() {
      _categoryId = result.id;
      _categoryName = result.name;
    });
    _refreshCount();
  }

  void _clearCategory() {
    setState(() {
      _categoryId = null;
      _categoryName = null;
    });
    _refreshCount();
  }

  Future<void> _pickVendor() async {
    List<AdminVendorOption> vendors;
    try {
      vendors = await _api.getVendorOptions(
        categoryId: _categoryId,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
      return;
    }
    if (!mounted) return;
    final result = await showVendorPicker(context, vendors: vendors, currentName: _vendorName);
    if (result == null) return;
    setState(() => _vendorName = result);
    _refreshCount();
  }

  void _clearVendor() {
    setState(() => _vendorName = null);
    _refreshCount();
  }

  void _snack(String msg, {Color color = kAdminPrimary}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  /// Saves [bytes] under [fileName] and surfaces it exactly the way the
  /// order invoice download does: a system notification (tap opens the
  /// file with the device's default viewer) plus a copy in the public
  /// Downloads folder — falling back to the share sheet on older Android
  /// where MediaStore's Downloads collection doesn't exist.
  Future<void> _saveAndOpen(Uint8List bytes, String fileName, {required String notificationTitle}) async {
    try {
      final saveDir = await getApplicationDocumentsDirectory();
      final filePath = '${saveDir.path}/$fileName';
      await File(filePath).writeAsBytes(bytes);

      // System notification carries the tap-to-open action (see
      // PushNotificationService) — it always opens the app-private copy
      // above, which is guaranteed to exist regardless of Android version.
      PushNotificationService.instance.showFileDownloadedNotification(
        title: notificationTitle,
        body: fileName,
        filePath: filePath,
      );

      // Also write a copy into the real public Downloads folder via
      // MediaStore — needs no storage permission on Android 10+. Returns
      // null on Android 9 and below, in which case fall back to the share
      // sheet so the admin can still save it wherever they like.
      final downloadsUri = await MediaScanner.saveToDownloads(
        fileName: fileName,
        bytes: bytes,
        mimeType: _xlsxMimeType,
      );

      if (!mounted) return;
      if (downloadsUri != null) {
        Fluttertoast.showToast(
          msg: '✓ Saved to Downloads: $fileName',
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.BOTTOM,
        );
      } else {
        Fluttertoast.showToast(
          msg: '✓ Downloaded: $fileName',
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.BOTTOM,
        );
        Share.shareXFiles([XFile(filePath)], text: fileName);
      }
    } catch (e) {
      if (!mounted) return;
      _snack('Failed to save file: $e', color: kDanger);
    }
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final bytes = await _api.exportProducts(
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
        categoryId: _categoryId,
        vendorName: _vendorName,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() => _exporting = false);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      await _saveAndOpen(bytes, 'products-export-$timestamp.xlsx', notificationTitle: 'Products exported');
    } catch (e) {
      if (!mounted) return;
      setState(() => _exporting = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
    }
  }

  Future<void> _downloadTemplate() async {
    setState(() => _downloadingTemplate = true);
    try {
      final bytes = await _api.downloadImportTemplate();
      if (!mounted) return;
      setState(() => _downloadingTemplate = false);
      await _saveAndOpen(bytes, 'product-import-template.xlsx', notificationTitle: 'Import template downloaded');
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloadingTemplate = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
    }
  }

  Future<void> _pickImportFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (result == null || result.files.single.path == null) return;
    setState(() {
      _pickedFile = File(result.files.single.path!);
      _importResult = null;
    });
  }

  Future<void> _runImport() async {
    final file = _pickedFile;
    if (file == null) return;
    setState(() {
      _importing = true;
      _importResult = null;
    });
    try {
      final result = await _api.importProducts(file, areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _importResult = result;
        _importing = false;
        _pickedFile = null;
      });
      // A successful import can add/remove products matching the current
      // filters (new rows created, an existing one's category/vendor
      // changed) — refresh the "N products match" count right away instead
      // of leaving it stale until the admin navigates away and back.
      _refreshCount();
      _snack(result.message, color: result.failedCount == 0 ? kSuccess : kWarning);
    } catch (e) {
      if (!mounted) return;
      setState(() => _importing = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Import / Export Products'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AdminSpace.lg),
          children: [
            _buildExportCard(),
            const SizedBox(height: AdminSpace.lg),
            _buildImportCard(),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildExportCard() {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminSectionLabel('Export Products'),
          const SizedBox(height: 4),
          Text(
            'Download the products matching these filters as an Excel file — re-import it later to bulk-update them.',
            style: AdminText.subtitle,
          ),
          const SizedBox(height: AdminSpace.md),
          AdminSearchField(hint: 'Search products, vendor or SKU…', onChanged: _onSearchChanged),
          const SizedBox(height: AdminSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: AdminFilterChips(
              options: const ['All', 'In Stock', 'Out of Stock', 'Active', 'Inactive'],
              selected: _filter,
              onSelect: (f) {
                setState(() => _filter = f);
                _refreshCount();
              },
            ),
          ),
          const SizedBox(height: AdminSpace.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AdminFilterPickerChip(
                  icon: Icons.category_outlined,
                  placeholder: 'Category',
                  value: _categoryName,
                  onTap: _pickCategory,
                  onClear: _clearCategory,
                ),
                AdminFilterPickerChip(
                  icon: Icons.storefront_outlined,
                  placeholder: 'Vendor',
                  value: _vendorName,
                  onTap: _pickVendor,
                  onClear: _clearVendor,
                ),
              ],
            ),
          ),
          const SizedBox(height: AdminSpace.md),
          Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 16, color: kEyebrow),
              const SizedBox(width: 6),
              Text(
                _countLoading
                    ? 'Counting…'
                    : _matchingCount == null
                        ? 'Could not count matching products'
                        : '$_matchingCount product${_matchingCount == 1 ? '' : 's'} match these filters',
                style: AdminText.subtitle,
              ),
            ],
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFilledButton(
            label: 'Export to Excel',
            icon: Icons.file_download_outlined,
            loading: _exporting,
            onPressed: (_matchingCount == 0) ? null : _export,
          ),
        ],
      ),
    );
  }

  Widget _buildImportCard() {
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminSectionLabel('Import Products'),
          const SizedBox(height: 4),
          Text(
            'Upload a filled .xlsx file to bulk create/update products. Rows import in batches of 50 — '
            'if one row or batch fails, the rest of the file still imports.',
            style: AdminText.subtitle,
          ),
          const SizedBox(height: AdminSpace.md),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: _downloadingTemplate ? null : _downloadTemplate,
              icon: _downloadingTemplate
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.description_outlined, size: 18),
              label: const Text('Download Import Template', style: TextStyle(fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: kAdminPrimary,
                side: const BorderSide(color: kAdminPrimary),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          if (!_canWrite) ...[
            const SizedBox(height: AdminSpace.md),
            Text(
              'You have read-only access to Products — ask a Super Admin for write access to import.',
              style: AdminText.subtitle,
            ),
          ] else ...[
            const SizedBox(height: AdminSpace.lg),
            InkWell(
              onTap: _importing ? null : _pickImportFile,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 140),
                padding: const EdgeInsets.symmetric(vertical: AdminSpace.xl, horizontal: AdminSpace.lg),
                decoration: BoxDecoration(
                  color: kAdminPageBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _pickedFile != null ? kAdminPrimary : kCardBorder,
                    width: _pickedFile != null ? 1.6 : 1.2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _pickedFile != null ? Icons.description_rounded : Icons.upload_file_outlined,
                      size: 44,
                      color: _pickedFile != null ? kAdminPrimary : kEyebrow,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _pickedFile?.path.split(Platform.pathSeparator).last ?? 'Tap to choose an .xlsx file',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _pickedFile != null
                          ? AdminText.body.copyWith(fontWeight: FontWeight.w700, color: kInk)
                          : AdminText.title,
                    ),
                    if (_pickedFile == null) ...[
                      const SizedBox(height: 4),
                      Text('.xlsx files only', style: AdminText.caption),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFilledButton(
              label: 'Upload & Import',
              icon: Icons.cloud_upload_outlined,
              loading: _importing,
              onPressed: _pickedFile == null ? null : _runImport,
            ),
          ],
          if (_importResult != null) ...[
            const SizedBox(height: AdminSpace.lg),
            _buildImportResult(_importResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildImportResult(AdminImportResult result) {
    return Container(
      padding: const EdgeInsets.all(AdminSpace.md),
      decoration: BoxDecoration(
        color: kAdminPageBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Import result', style: AdminText.title),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusPill(label: '${result.createdCount} created', color: kSuccess, dense: true),
              StatusPill(label: '${result.updatedCount} updated', color: kAdminPrimary, dense: true),
              if (result.unchangedCount > 0)
                StatusPill(label: '${result.unchangedCount} unchanged', color: kEyebrow, dense: true),
              if (result.failedCount > 0)
                StatusPill(label: '${result.failedCount} failed', color: kDanger, dense: true),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${result.totalRows} row${result.totalRows == 1 ? '' : 's'} in the file — '
            '${result.createdCount} new, ${result.updatedCount} actually changed'
            '${result.unchangedCount > 0 ? ', ${result.unchangedCount} already up to date' : ''}'
            '${result.failedCount > 0 ? ', ${result.failedCount} failed' : ''}.',
            style: AdminText.subtitle,
          ),
          if (result.errors.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: kDanger),
                const SizedBox(width: 6),
                Text('Failed rows — fix these and re-import', style: AdminText.sectionLabel.copyWith(color: kDanger)),
              ],
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: result.errors.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  final err = result.errors[i];
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: kDangerSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Row ${err.row}${(err.sku != null && err.sku!.isNotEmpty) ? ' · SKU ${err.sku}' : ''}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kDanger),
                        ),
                        const SizedBox(height: 3),
                        Text(err.message, style: AdminText.body.copyWith(color: kInk)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
