import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import 'admin_categories_screen.dart' show showCategoryPicker;
import 'admin_vendors_screen.dart' show showVendorPicker;
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import '../widgets/html_editable_field.dart';
import '../widgets/admin_ui.dart';

/// Renders a price for a text field's initial value without losing a
/// fractional part (e.g. 4.5) — a flat `toStringAsFixed(0)` would silently
/// round it to 5, and re-saving the form would then overwrite the real
/// price. Whole prices still show without a trailing ".0" so the field
/// isn't cluttered for the common case. Same convention as
/// AdminDeliveryTypesScreen's price field.
String _fmtPrice(double price) => price == price.truncateToDouble() ? price.toStringAsFixed(0) : price.toString();

class AdminProductFormScreen extends StatefulWidget {
  final AdminProduct? product;
  final String? vendorName;
  const AdminProductFormScreen({super.key, this.product, this.vendorName});

  @override
  State<AdminProductFormScreen> createState() => _AdminProductFormScreenState();
}

class _AdminProductFormScreenState extends State<AdminProductFormScreen> with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _skuCtrl;
  late TextEditingController _vendorCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _salePriceCtrl;
  late TextEditingController _minQtyCtrl;
  late TextEditingController _maxQtyCtrl;
  late TextEditingController _stockCtrl;
  late TextEditingController _shortDescCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _nameTeCtrl;
  late TextEditingController _shortDescTeCtrl;
  late TextEditingController _descTeCtrl;
  late TabController _localeTabController;
  int? _selectedCategoryId;
  String? _selectedCategoryName;
  late bool _active;
  // Optional narrowing below the vendor's own areas — empty means no
  // override, this product follows the vendor's own areas everywhere (see
  // Models/Catalog/ProductArea.cs on the backend).
  late List<int> _selectedAreaIds;

  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
  List<AdminVendorOption> _vendors = [];
  bool _loadingVendors = true;
  // Scoped to whichever vendor is currently selected — never every area
  // system-wide, since a product can only ever be restricted to a subset of
  // its own vendor's serviceable areas (see Models/Catalog/ProductArea.cs).
  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  int? _vendorId;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control (fields, pickers, Save, image/variant
  // actions) stays hidden/disabled until the server confirms write access —
  // same convention as the dashboard's Roles & Access tile. The backend
  // remains the sole enforcement authority regardless of this flag.
  bool _canWrite = false;

  // Image gallery state. A product can carry several images; the first one
  // (lowest position) is used as the thumbnail everywhere else in the app.
  // `_pickedImages` are locally-picked-but-not-yet-uploaded files (create
  // mode, where there's no product id to upload against yet — they're
  // uploaded right after the product is created, in _save()). In edit mode
  // a pick uploads immediately instead.
  List<File> _pickedImages = [];
  List<AdminProductImage> _images = [];
  bool _loadingImages = false;
  bool _imagesBusy = false;

  // Variants only apply to an already-created product (they're real child
  // Product rows keyed off the parent's id) — always empty in create mode.
  List<AdminProductVariant> _variants = [];
  bool _loadingVariants = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameCtrl      = TextEditingController(text: p?.name ?? '');
    _skuCtrl       = TextEditingController(text: p?.sku ?? '');
    _vendorCtrl    = TextEditingController(text: p?.vendorName ?? widget.vendorName ?? '');
    _priceCtrl     = TextEditingController(text: p != null ? _fmtPrice(p.price) : '');
    _salePriceCtrl = TextEditingController(
        text: p?.specialPrice != null ? _fmtPrice(p!.specialPrice!) : '');
    _minQtyCtrl    = TextEditingController(text: p?.minQty != null ? '${p!.minQty}' : '1');
    _maxQtyCtrl    = TextEditingController(text: p?.maxQty != null ? '${p!.maxQty}' : '');
    // A real, non-zero stock qty on an existing product is always shown as-is
    // — that's live inventory data, never overridden. But a lot of the
    // catalog never had inventory tracked at all (stockQty comes back 0),
    // same as a brand new product — so it gets the same 10 default rather
    // than opening every one of those edit screens on a stark "0".
    final showDefaultStock = p == null || p.stockQty == 0;
    _stockCtrl     = TextEditingController(text: showDefaultStock ? '10' : '${p.stockQty}');
    _shortDescCtrl = TextEditingController(text: p?.shortDescription ?? '');
    _descCtrl      = TextEditingController(text: p?.description ?? '');
    _nameTeCtrl        = TextEditingController(text: p?.nameTe ?? '');
    _shortDescTeCtrl   = TextEditingController(text: p?.shortDescriptionTe ?? '');
    _descTeCtrl        = TextEditingController(text: p?.descriptionTe ?? '');
    _localeTabController = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    _selectedCategoryId = p?.categoryId;
    _selectedCategoryName = p?.categoryName;
    _active  = p?.active ?? true;
    _selectedAreaIds = p?.areas.map((a) => a.id).toList() ?? [];
    _loadCategories();
    _loadVendorsThenAreas();
    _loadPermission();
    if (p != null) {
      _loadVariants();
      _loadImages();
    }
  }

  Future<void> _loadPermission() async {
    try {
      final permissions = await _api.getMyPermissions();
      if (!mounted) return;
      setState(() => _canWrite = permissions['global_products']?.canWrite ?? false);
    } catch (_) {
      // Leave write UI hidden on failure — fail-closed, not a blocking error.
    }
  }

  Future<void> _loadVariants() async {
    setState(() => _loadingVariants = true);
    try {
      final variants = await _api.getVariants(widget.product!.id);
      if (!mounted) return;
      setState(() {
        _variants = variants;
        _loadingVariants = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingVariants = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _openVariantDialog({AdminProductVariant? variant}) async {
    final defaultLabel = variant?.label ?? (_variants.isNotEmpty ? _variants.first.label : 'Weight');
    final result = await showDialog<_VariantFormResult>(
      context: context,
      builder: (_) => _VariantFormDialog(variant: variant, defaultLabel: defaultLabel),
    );
    if (result == null || !mounted) return;

    try {
      if (variant == null) {
        await _api.createVariant(
          widget.product!.id,
          value: result.value,
          label: result.label,
          price: result.price,
          specialPrice: result.specialPrice,
          stockQty: result.stockQty,
          active: result.active,
          minQty: result.minQty,
          maxQty: result.maxQty,
        );
        _snack('Variant "${result.value}" added');
      } else {
        await _api.updateVariant(
          widget.product!.id,
          variant.id,
          value: result.value,
          label: result.label,
          price: result.price,
          specialPrice: result.specialPrice,
          stockQty: result.stockQty,
          active: result.active,
          minQty: result.minQty,
          maxQty: result.maxQty,
        );
        _snack('Variant "${result.value}" updated');
      }
      await _loadVariants();
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _deleteVariant(AdminProductVariant variant) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Variant',
      message: 'Remove the "${variant.value}" variant? This deletes it permanently.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await _api.deleteVariant(widget.product!.id, variant.id);
      _snack('Variant removed');
      await _loadVariants();
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _loadImages() async {
    setState(() => _loadingImages = true);
    try {
      final images = await _api.getProductImages(widget.product!.id);
      if (!mounted) return;
      setState(() {
        _images = images;
        _loadingImages = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingImages = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  /// Lets the admin pick several photos at once — a product commonly needs
  /// more than one angle/packshot, not just a single thumbnail.
  Future<void> _pickImages() async {
    // Resize before compressing — a full-resolution phone camera photo
    // (12MP+) still comes out several MB even at quality 85 if the pixel
    // dimensions aren't capped first. 1600px is plenty for a product photo
    // shown as a thumbnail/detail image, never a print or a zoomable asset.
    final picked = await ImagePicker().pickMultiImage(imageQuality: 85, maxWidth: 1600, maxHeight: 1600);
    if (picked.isEmpty || !mounted) return;
    final files = picked.map((p) => File(p.path)).toList();

    if (widget.product == null) {
      // Create mode: no product id yet — stage locally, uploaded in _save().
      setState(() => _pickedImages = [..._pickedImages, ...files]);
      return;
    }

    setState(() => _imagesBusy = true);
    var failures = 0;
    for (final file in files) {
      try {
        await _api.addProductImage(widget.product!.id, file);
      } catch (_) {
        failures++;
      }
    }
    await _loadImages();
    if (!mounted) return;
    setState(() => _imagesBusy = false);
    _snack(failures == 0
        ? '${files.length} image${files.length == 1 ? '' : 's'} added'
        : '${files.length - failures}/${files.length} images added — $failures failed');
  }

  void _removePickedImage(int index) {
    setState(() => _pickedImages = [..._pickedImages]..removeAt(index));
  }

  Future<void> _deleteImage(AdminProductImage image) async {
    if (widget.product == null) return;
    setState(() => _imagesBusy = true);
    try {
      await _api.deleteProductImage(widget.product!.id, image.id);
      if (!mounted) return;
      setState(() => _images = _images.where((i) => i.id != image.id).toList());
      _snack('Image removed');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _imagesBusy = false);
    }
  }

  Future<void> _setPrimaryImage(AdminProductImage image) async {
    if (widget.product == null) return;
    setState(() => _imagesBusy = true);
    try {
      await _api.setPrimaryProductImage(widget.product!.id, image.id);
      await _loadImages();
      if (!mounted) return;
      _snack('Main image updated');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _imagesBusy = false);
    }
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _loadingCategories = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  // Vendor/category are shared, locale-invariant selections — what's saved
  // (vendorName / categoryId) never changes with the tab. But both entities
  // already carry their own Telugu name, so purely for display, show that
  // name while the Telugu tab is active instead of always showing English.
  String get _displayVendorName {
    final english = _vendorCtrl.text.trim();
    if (english.isEmpty || _localeTabController.index != 1) return english;
    final match = _vendors.where((v) => v.name == english);
    final te = match.isEmpty ? null : match.first.nameTe;
    return (te != null && te.trim().isNotEmpty) ? te : english;
  }

  String? get _displayCategoryName {
    if (_selectedCategoryName == null || _localeTabController.index != 1) return _selectedCategoryName;
    final match = _categories.where((c) => c.id == _selectedCategoryId);
    final te = match.isEmpty ? null : match.first.nameTe;
    return (te != null && te.trim().isNotEmpty) ? te : _selectedCategoryName;
  }

  // Areas can only be resolved once the vendor is known (they need to be
  // scoped to it — see _loadAreasForCurrentVendor), so this loads vendors
  // first and only then areas, instead of firing both in parallel from
  // initState like every other independent lookup on this screen.
  Future<void> _loadVendorsThenAreas() async {
    try {
      final vendors = await _api.getVendorOptions(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _vendors = vendors;
        _loadingVendors = false;
        _vendorId = _resolveVendorId(_vendorCtrl.text);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingVendors = false);
    }
    await _loadAreasForCurrentVendor();
  }

  // Vendor names are unique (enforced server-side — see
  // AdminVendorsController.Create/Update's conflict check), so matching the
  // form's free-text vendor field against the already-loaded option list is
  // a reliable way to recover an id from a name-only field.
  int? _resolveVendorId(String vendorName) {
    final name = vendorName.trim();
    if (name.isEmpty) return null;
    for (final v in _vendors) {
      if (v.name.trim().toLowerCase() == name.toLowerCase()) return v.id;
    }
    return null;
  }

  /// Only offers areas the CURRENTLY selected vendor actually serves — a
  /// product can only ever narrow below its own vendor's areas, never
  /// outside them (see Models/Catalog/ProductArea.cs). No vendor selected
  /// yet (or a brand-new vendor name not in the system) means there's
  /// nothing valid to scope to, so the picker offers nothing until a real
  /// vendor is chosen.
  Future<void> _loadAreasForCurrentVendor() async {
    final vendorId = _vendorId;
    if (vendorId == null) {
      if (!mounted) return;
      setState(() {
        _areas = [];
        _loadingAreas = false;
        _selectedAreaIds = [];
      });
      return;
    }
    setState(() => _loadingAreas = true);
    try {
      final detail = await _api.getVendorDetail(vendorId);
      if (!mounted) return;
      setState(() {
        _areas = detail.areas;
        _loadingAreas = false;
        // Drop any previously-selected area that isn't valid for this
        // vendor (relevant when the vendor was just changed, not on first
        // load — an existing product's own saved areas are always a
        // subset of its vendor's areas already).
        final validIds = _areas.map((a) => a.id).toSet();
        _selectedAreaIds = _selectedAreaIds.where(validIds.contains).toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _areas = [];
        _loadingAreas = false;
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _vendorCtrl.dispose();
    _priceCtrl.dispose();
    _salePriceCtrl.dispose();
    _minQtyCtrl.dispose();
    _maxQtyCtrl.dispose();
    _stockCtrl.dispose();
    _shortDescCtrl.dispose();
    _descCtrl.dispose();
    _nameTeCtrl.dispose();
    _shortDescTeCtrl.dispose();
    _descTeCtrl.dispose();
    _localeTabController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final p = widget.product;
    final qty = int.tryParse(_stockCtrl.text.trim()) ?? 0;
    final price = double.parse(_priceCtrl.text.trim());
    final specialPrice = _salePriceCtrl.text.trim().isEmpty
        ? null
        : double.tryParse(_salePriceCtrl.text.trim());
    final minQty = int.tryParse(_minQtyCtrl.text.trim()) ?? 1;
    final maxQty = _maxQtyCtrl.text.trim().isEmpty
        ? null
        : int.tryParse(_maxQtyCtrl.text.trim());

    try {
      final AdminProduct result;
      if (p == null) {
        result = await _api.createProduct(
          name: _nameCtrl.text.trim(),
          sku: _skuCtrl.text.trim(),
          vendorName: _vendorCtrl.text.trim(),
          categoryId: _selectedCategoryId,
          categoryName: _selectedCategoryId == null ? _selectedCategoryName : null,
          price: price,
          specialPrice: specialPrice,
          stockQty: qty,
          inStock: qty > 0,
          active: _active,
          shortDescription: _shortDescCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          nameTe: _nameTeCtrl.text.trim(),
          shortDescriptionTe: _shortDescTeCtrl.text.trim(),
          descriptionTe: _descTeCtrl.text.trim(),
          minQty: minQty,
          maxQty: maxQty,
          areaIds: _selectedAreaIds,
        );
        // Image upload needs a real product id, which only exists after
        // create succeeds — upload the staged files now, before returning.
        for (final file in _pickedImages) {
          try {
            await _api.addProductImage(result.id, file);
          } catch (_) {
            // Product itself was created fine — don't fail the whole save
            // over a secondary image upload error; the user can retry from Edit.
          }
        }
      } else {
        result = await _api.updateProduct(
          p.id,
          name: _nameCtrl.text.trim(),
          sku: _skuCtrl.text.trim(),
          vendorName: _vendorCtrl.text.trim(),
          categoryId: _selectedCategoryId,
          categoryName: _selectedCategoryId == null ? _selectedCategoryName : null,
          price: price,
          specialPrice: specialPrice,
          stockQty: qty,
          inStock: qty > 0,
          active: _active,
          shortDescription: _shortDescCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          nameTe: _nameTeCtrl.text.trim(),
          shortDescriptionTe: _shortDescTeCtrl.text.trim(),
          descriptionTe: _descTeCtrl.text.trim(),
          minQty: minQty,
          maxQty: maxQty,
          areaIds: _selectedAreaIds,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.product != null;

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(isEdit ? 'Edit Product' : 'Add Product'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            if (!_canWrite) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kAdminPrimarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.visibility_outlined, size: 16, color: kAdminPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have view-only access to Global Products.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kAdminPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kDangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
              ),
              const SizedBox(height: 14),
            ],
            AdminFieldLabel(
              label: 'Product Images',
              child: _ImageGalleryGrid(
                images: _images,
                pickedFiles: _pickedImages,
                loading: _loadingImages,
                busy: _imagesBusy,
                canWrite: _canWrite,
                onAdd: _pickImages,
                onRemovePicked: _removePickedImage,
                onDelete: _deleteImage,
                onSetPrimary: _setPrimaryImage,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kCardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: TabBar(
                controller: _localeTabController,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                indicatorColor: kAdminPrimary,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                tabs: const [Tab(text: 'English'), Tab(text: 'తెలుగు')],
              ),
            ),
            const SizedBox(height: 14),
            if (_localeTabController.index == 0)
              _EnglishContentFields(
                nameCtrl: _nameCtrl,
                shortDescCtrl: _shortDescCtrl,
                descCtrl: _descCtrl,
                enabled: _canWrite,
              )
            else
              _TeluguContentFields(
                nameCtrl: _nameTeCtrl,
                shortDescCtrl: _shortDescTeCtrl,
                descCtrl: _descTeCtrl,
                enabled: _canWrite,
              ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: AdminFieldLabel(
                  label: 'SKU *',
                  child: TextFormField(
                    controller: _skuCtrl,
                    enabled: _canWrite,
                    decoration: adminInputDecoration('e.g. DD-001'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AdminFieldLabel(
                  label: 'Vendor *',
                  child: FormField<String>(
                    initialValue: _vendorCtrl.text,
                    validator: (_) =>
                        _vendorCtrl.text.trim().isEmpty ? 'Required' : null,
                    builder: (state) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _loadingVendors
                            ? Container(
                                height: 48,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: kCardBorder)),
                                child: const SizedBox(
                                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                              )
                            : InkWell(
                                borderRadius: BorderRadius.circular(12),
                                // Also locked while saving — otherwise a tap here
                                // during the in-flight save pushes this picker's
                                // route on top of the screen, and _save()'s own
                                // pop (once the request completes) closes
                                // whichever route is topmost — this picker,
                                // not the product screen — handing it an
                                // AdminProduct where it expected a vendor name.
                                onTap: (!_canWrite || _saving) ? null : () async {
                                  final result = await showVendorPicker(
                                    context,
                                    vendors: _vendors,
                                    currentName: _vendorCtrl.text.trim().isEmpty
                                        ? null
                                        : _vendorCtrl.text.trim(),
                                    preferTelugu: _localeTabController.index == 1,
                                  );
                                  if (result == null) return;
                                  setState(() {
                                    _vendorCtrl.text = result;
                                    _vendorId = _resolveVendorId(result);
                                  });
                                  state.didChange(result);
                                  _loadAreasForCurrentVendor();
                                },
                                child: Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: state.hasError ? kDanger : kCardBorder),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _vendorCtrl.text.isEmpty ? 'Select vendor' : _displayVendorName,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: _vendorCtrl.text.isEmpty ? kEyebrow : kInk,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                    ],
                                  ),
                                ),
                              ),
                        if (state.hasError) ...[
                          const SizedBox(height: 6),
                          Text(state.errorText!, style: const TextStyle(fontSize: 12, color: kDanger)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Category *',
              child: FormField<int>(
                initialValue: _selectedCategoryId,
                validator: (_) => _selectedCategoryId == null && (_selectedCategoryName == null || _selectedCategoryName!.isEmpty)
                    ? 'Category is required'
                    : null,
                builder: (state) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _loadingCategories
                        ? Container(
                            height: 48,
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: kCardBorder)),
                            child: const SizedBox(
                                width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                          )
                        : InkWell(
                            borderRadius: BorderRadius.circular(12),
                            // Also locked while saving — see the matching note
                            // on the Vendor field's onTap above for why.
                            onTap: (!_canWrite || _saving) ? null : () async {
                              final result = await showCategoryPicker(
                                context,
                                categories: _categories,
                                title: 'Select Category',
                                preferTelugu: _localeTabController.index == 1,
                              );
                              if (result == null) return;
                              setState(() {
                                _selectedCategoryId = result.id;
                                _selectedCategoryName = result.name;
                              });
                              state.didChange(result.id);
                            },
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: state.hasError ? kDanger : kCardBorder),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _displayCategoryName ?? 'Select category',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _selectedCategoryName == null ? kEyebrow : kInk,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                ],
                              ),
                            ),
                          ),
                    if (state.hasError) ...[
                      const SizedBox(height: 6),
                      Text(state.errorText!, style: const TextStyle(fontSize: 12, color: kDanger)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: AdminFieldLabel(
                  label: 'Price (₹) *',
                  child: TextFormField(
                    controller: _priceCtrl,
                    enabled: _canWrite,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    decoration: adminInputDecoration('e.g. 299 or 4.50'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AdminFieldLabel(
                  label: 'Sale Price (₹)',
                  child: TextFormField(
                    controller: _salePriceCtrl,
                    enabled: _canWrite,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    decoration: adminInputDecoration('Optional'),
                    // Optional field, but if set it must be a real discount —
                    // a sale price >= the regular price would silently
                    // become the price actually charged storefront-wide
                    // (discountPercent goes negative, hiding the badge, with
                    // no other warning anywhere).
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final sale = double.tryParse(v.trim());
                      if (sale == null) return 'Invalid number';
                      if (sale <= 0) return 'Must be greater than 0';
                      final price = double.tryParse(_priceCtrl.text.trim());
                      if (price != null && sale >= price) return 'Must be less than Price';
                      return null;
                    },
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: AdminFieldLabel(
                  label: 'Min Qty',
                  child: TextFormField(
                    controller: _minQtyCtrl,
                    enabled: _canWrite,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: adminInputDecoration('Default: 1'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AdminFieldLabel(
                  label: 'Max Qty',
                  child: TextFormField(
                    controller: _maxQtyCtrl,
                    enabled: _canWrite,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: adminInputDecoration('Optional'),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Stock Quantity *',
              child: TextFormField(
                controller: _stockCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('e.g. 100'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
                // There's no separate "in stock" flag anywhere in the data
                // model — stock status has only ever meant "quantity > 0"
                // everywhere else in this app. A disconnected toggle here
                // would just be lying to whoever sets it, so this is a live
                // read-only reflection of the number above instead.
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 6),
            Builder(builder: (context) {
              final inStock = (int.tryParse(_stockCtrl.text.trim()) ?? 0) > 0;
              return Row(
                children: [
                  Icon(inStock ? Icons.check_circle_rounded : Icons.cancel_rounded, size: 15, color: inStock ? kSuccess : kDanger),
                  const SizedBox(width: 6),
                  Text(inStock ? 'Will show as In Stock' : 'Will show as Out of Stock', style: AdminText.caption),
                ],
              );
            }),
            const SizedBox(height: 14),
            _PToggleRow(
              label: 'Active / Visible',
              value: _active,
              onChanged: !_canWrite ? null : (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Restrict to Areas (optional)',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: (!_canWrite || _loadingAreas || _vendorId == null) ? null : () async {
                  final result = await showMultiAreaPicker(
                    context,
                    areas: _areas,
                    title: 'Restrict This Product to Areas',
                    initialSelectedIds: _selectedAreaIds,
                  );
                  if (result == null) return;
                  setState(() => _selectedAreaIds = result.map((a) => a.id).toList());
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedAreaIds.isEmpty ? Icons.map_outlined : Icons.map_rounded,
                        size: 18,
                        color: _selectedAreaIds.isEmpty ? kEyebrow : kAdminPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingAreas
                            ? const Text('Loading areas…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : _vendorId == null
                                ? const Text('Select a vendor first', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                                : Text(
                                    _selectedAreaIds.isEmpty
                                        ? "No override — follows the vendor's own areas"
                                        : '${_selectedAreaIds.length} area${_selectedAreaIds.length == 1 ? '' : 's'} only',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: _selectedAreaIds.isEmpty ? FontWeight.w500 : FontWeight.w700,
                                      color: _selectedAreaIds.isEmpty ? kEyebrow : kInk,
                                    ),
                                  ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            if (_selectedAreaIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedAreaIds.map((id) {
                  final match = _areas.where((a) => a.id == id);
                  final name = match.isEmpty ? 'Area #$id' : match.first.name;
                  return Chip(
                    label: Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    backgroundColor: kAdminPrimarySoft,
                    deleteIcon: _canWrite ? const Icon(Icons.close_rounded, size: 16) : null,
                    onDeleted: !_canWrite
                        ? null
                        : () => setState(() => _selectedAreaIds.remove(id)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide.none,
                  );
                }).toList(),
              ),
            ],
            if (isEdit) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  const Text('Variants', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
                  const Spacer(),
                  if (_canWrite)
                    TextButton.icon(
                      onPressed: () => _openVariantDialog(),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Variant', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      style: TextButton.styleFrom(foregroundColor: kAdminPrimary),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loadingVariants)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                )
              else if (_variants.isEmpty)
                AdminCard(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text('No variants — e.g. different weights or sizes', style: AdminText.subtitle),
                  ),
                )
              else
                ..._variants.map((v) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _VariantCard(
                        variant: v,
                        canWrite: _canWrite,
                        onEdit: () => _openVariantDialog(variant: v),
                        onDelete: () => _deleteVariant(v),
                      ),
                    )),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: !_canWrite
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: AdminFilledButton(
                  label: isEdit ? 'Save Changes' : 'Add Product',
                  onPressed: _save,
                  loading: _saving,
                ),
              ),
            ),
    );
  }
}

/// English tab of the Name/Short Description/Description group — always
/// required (this is the fallback text shown to Telugu users too when the
/// Telugu tab is left blank, see AdminGlobalProductsController.Create/Update).
class _EnglishContentFields extends StatelessWidget {
  final TextEditingController nameCtrl;
  final TextEditingController shortDescCtrl;
  final TextEditingController descCtrl;
  final bool enabled;
  const _EnglishContentFields({required this.nameCtrl, required this.shortDescCtrl, required this.descCtrl, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminFieldLabel(
          label: 'Product Name *',
          child: TextFormField(
            controller: nameCtrl,
            enabled: enabled,
            decoration: adminInputDecoration('e.g. Telugu Grammar Book'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
          ),
        ),
        const SizedBox(height: 14),
        AdminFieldLabel(
          label: 'Short Description',
          child: HtmlEditableField(
            controller: shortDescCtrl,
            hint: 'One-line teaser shown under the product name',
            minLines: 2,
            maxLines: 4,
            enabled: enabled,
          ),
        ),
        const SizedBox(height: 14),
        AdminFieldLabel(
          label: 'Description',
          child: HtmlEditableField(
            controller: descCtrl,
            hint: 'Full product description — HTML is supported (this is stored and rendered as-is on the storefront)',
            minLines: 6,
            maxLines: 14,
            enabled: enabled,
          ),
        ),
      ],
    );
  }
}

/// Telugu tab — entirely optional. Any field left blank falls back to
/// showing the English text to Telugu-locale customers instead of leaving
/// it empty (see AdminGlobalProductsController.Create/Update).
class _TeluguContentFields extends StatelessWidget {
  final TextEditingController nameCtrl;
  final TextEditingController shortDescCtrl;
  final TextEditingController descCtrl;
  final bool enabled;
  const _TeluguContentFields({required this.nameCtrl, required this.shortDescCtrl, required this.descCtrl, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
     /*   Container(
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: kAdminPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Optional — leave blank to show the English text to Telugu-locale customers',
                  style: TextStyle(fontSize: 11.5, color: kAdminPrimary),
                ),
              ),
            ],
          ),
        ),*/
        AdminFieldLabel(
          label: 'Product Name (Telugu)',
          child: TextFormField(
            controller: nameCtrl,
            enabled: enabled,
            decoration: adminInputDecoration('తెలుగులో ఉత్పత్తి పేరు'),
          ),
        ),
        const SizedBox(height: 14),
        AdminFieldLabel(
          label: 'Short Description (Telugu)',
          child: HtmlEditableField(
            controller: shortDescCtrl,
            hint: 'తెలుగులో చిన్న వివరణ',
            minLines: 2,
            maxLines: 4,
            enabled: enabled,
          ),
        ),
        const SizedBox(height: 14),
        AdminFieldLabel(
          label: 'Description (Telugu)',
          child: HtmlEditableField(
            controller: descCtrl,
            hint: 'తెలుగులో పూర్తి వివరణ',
            minLines: 6,
            maxLines: 14,
            enabled: enabled,
          ),
        ),
      ],
    );
  }
}

/// Multi-image gallery: existing uploaded images (edit mode) plus any
/// locally-picked-but-not-yet-uploaded files (create mode), shown as a grid
/// of tiles with an "Add" tile at the end. The first tile is always the
/// product's primary/thumbnail image; a star badge lets the admin promote
/// any other image to that spot.
class _ImageGalleryGrid extends StatelessWidget {
  final List<AdminProductImage> images;
  final List<File> pickedFiles;
  final bool loading;
  final bool busy;
  final bool canWrite;
  final VoidCallback onAdd;
  final void Function(int index) onRemovePicked;
  final void Function(AdminProductImage) onDelete;
  final void Function(AdminProductImage) onSetPrimary;

  const _ImageGalleryGrid({
    required this.images,
    required this.pickedFiles,
    required this.loading,
    required this.busy,
    required this.canWrite,
    required this.onAdd,
    required this.onRemovePicked,
    required this.onDelete,
    required this.onSetPrimary,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < images.length; i++)
              _GalleryTile(
                key: ValueKey('img-${images[i].id}'),
                image: NetworkImage(images[i].url ?? ''),
                isPrimary: i == 0,
                busy: busy,
                canWrite: canWrite,
                onDelete: () => onDelete(images[i]),
                onSetPrimary: i == 0 ? null : () => onSetPrimary(images[i]),
              ),
            for (var i = 0; i < pickedFiles.length; i++)
              _GalleryTile(
                key: ValueKey('picked-$i-${pickedFiles[i].path}'),
                image: FileImage(pickedFiles[i]),
                isPrimary: images.isEmpty && i == 0,
                busy: busy,
                canWrite: canWrite,
                onDelete: () => onRemovePicked(i),
                onSetPrimary: null, // staged files aren't uploaded yet — no server position to change
              ),
            if (canWrite)
              InkWell(
                onTap: busy ? null : onAdd,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  alignment: Alignment.center,
                  child: busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary))
                      : const Icon(Icons.add_photo_alternate_outlined, size: 26, color: kEyebrow),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('JPG or PNG, up to 3MB each — the first photo is used as the thumbnail', style: TextStyle(fontSize: 10, color: kMuted)),
      ],
    );
  }
}

class _GalleryTile extends StatelessWidget {
  final ImageProvider image;
  final bool isPrimary;
  final bool busy;
  final bool canWrite;
  final VoidCallback onDelete;
  final VoidCallback? onSetPrimary;

  const _GalleryTile({
    super.key,
    required this.image,
    required this.isPrimary,
    required this.busy,
    required this.canWrite,
    required this.onDelete,
    required this.onSetPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isPrimary ? kAdminPrimary : kCardBorder, width: isPrimary ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image(
            image: image,
            fit: BoxFit.cover,
            errorBuilder: (ctx, error, stack) => const Icon(Icons.broken_image_rounded, size: 26, color: kEyebrow),
          ),
          if (isPrimary)
            Positioned(
              left: 3,
              top: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(color: kAdminPrimary, borderRadius: BorderRadius.circular(6)),
                child: const Text('Main', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ),
          if (!busy && canWrite && onSetPrimary != null)
            Positioned(
              left: 3,
              top: 3,
              child: InkWell(
                onTap: onSetPrimary,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)),
                  child: const Icon(Icons.star_outline_rounded, size: 12, color: Colors.white),
                ),
              ),
            ),
          if (!busy && canWrite)
            Positioned(
              right: 3,
              top: 3,
              child: InkWell(
                onTap: onDelete,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: kDanger, shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VariantCard extends StatelessWidget {
  final AdminProductVariant variant;
  final bool canWrite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _VariantCard({required this.variant, required this.canWrite, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(variant.value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: variant.active ? const Color(0xFF10B981).withValues(alpha: 0.1) : kEyebrow.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(variant.active ? 'Active' : 'Inactive', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: variant.active ? const Color(0xFF10B981) : kEyebrow)),
                  ),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  Text('₹${variant.effectivePrice.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kInk)),
                  if (variant.specialPrice != null) ...[
                    const SizedBox(width: 5),
                    Text('₹${variant.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 10, color: kEyebrow, decoration: TextDecoration.lineThrough)),
                  ],
                  const SizedBox(width: 8),
                  Text('Qty: ${variant.stockQty}', style: const TextStyle(fontSize: 11, color: kMuted)),
                ]),
              ],
            ),
          ),
          if (canWrite) ...[
            IconButton(onPressed: onEdit, icon: const Icon(Icons.edit_rounded, size: 17, color: kAdminPrimary), tooltip: 'Edit'),
            IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded, size: 17, color: kDanger), tooltip: 'Remove'),
          ],
        ],
      ),
    );
  }
}

class _VariantFormResult {
  final String value;
  final String? label;
  final double price;
  final double? specialPrice;
  final int stockQty;
  final bool active;
  final int minQty;
  final int? maxQty;
  const _VariantFormResult({
    required this.value,
    this.label,
    required this.price,
    this.specialPrice,
    required this.stockQty,
    required this.active,
    required this.minQty,
    this.maxQty,
  });
}

class _VariantFormDialog extends StatefulWidget {
  final AdminProductVariant? variant;
  final String defaultLabel;
  const _VariantFormDialog({required this.variant, required this.defaultLabel});

  @override
  State<_VariantFormDialog> createState() => _VariantFormDialogState();
}

class _VariantFormDialogState extends State<_VariantFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _valueCtrl;
  late TextEditingController _labelCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _salePriceCtrl;
  late TextEditingController _stockCtrl;
  late TextEditingController _minQtyCtrl;
  late TextEditingController _maxQtyCtrl;
  late bool _active;

  @override
  void initState() {
    super.initState();
    final v = widget.variant;
    _valueCtrl = TextEditingController(text: v?.value ?? '');
    _labelCtrl = TextEditingController(text: v?.label ?? widget.defaultLabel);
    _priceCtrl = TextEditingController(text: v != null ? _fmtPrice(v.price) : '');
    _salePriceCtrl = TextEditingController(text: v?.specialPrice != null ? _fmtPrice(v!.specialPrice!) : '');
    _stockCtrl = TextEditingController(text: v != null ? '${v.stockQty}' : '0');
    _minQtyCtrl = TextEditingController(text: v?.minQty != null ? '${v!.minQty}' : '1');
    _maxQtyCtrl = TextEditingController(text: v?.maxQty != null ? '${v!.maxQty}' : '');
    _active = v?.active ?? true;
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _labelCtrl.dispose();
    _priceCtrl.dispose();
    _salePriceCtrl.dispose();
    _stockCtrl.dispose();
    _minQtyCtrl.dispose();
    _maxQtyCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _VariantFormResult(
        value: _valueCtrl.text.trim(),
        label: _labelCtrl.text.trim().isEmpty ? null : _labelCtrl.text.trim(),
        price: double.parse(_priceCtrl.text.trim()),
        specialPrice: _salePriceCtrl.text.trim().isEmpty ? null : double.tryParse(_salePriceCtrl.text.trim()),
        stockQty: int.tryParse(_stockCtrl.text.trim()) ?? 0,
        active: _active,
        minQty: int.tryParse(_minQtyCtrl.text.trim()) ?? 1,
        maxQty: _maxQtyCtrl.text.trim().isEmpty ? null : int.tryParse(_maxQtyCtrl.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.variant != null;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isEdit ? 'Edit Variant' : 'Add Variant', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2)),
                const SizedBox(height: 18),
                AdminFieldLabel(
                  label: 'Value (e.g. "1kg") *',
                  child: TextFormField(
                    controller: _valueCtrl,
                    decoration: adminInputDecoration('e.g. 1kg'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 12),
                AdminFieldLabel(
                  label: 'Axis label (e.g. "Weight")',
                  child: TextFormField(controller: _labelCtrl, decoration: adminInputDecoration('e.g. Weight')),
                ),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: AdminFieldLabel(
                      label: 'Price (₹) *',
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                        decoration: adminInputDecoration('e.g. 200 or 4.50'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AdminFieldLabel(
                      label: 'Sale Price (₹)',
                      child: TextFormField(
                        controller: _salePriceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                        decoration: adminInputDecoration('Optional'),
                        // See the same validator on the product form's Sale
                        // Price field — a variant's sale price >= its own
                        // price is the same silent-overcharge bug, just at
                        // the variant level.
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final sale = double.tryParse(v.trim());
                          if (sale == null) return 'Invalid number';
                          if (sale <= 0) return 'Must be greater than 0';
                          final price = double.tryParse(_priceCtrl.text.trim());
                          if (price != null && sale >= price) return 'Must be less than Price';
                          return null;
                        },
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                AdminFieldLabel(
                  label: 'Stock Quantity *',
                  child: TextFormField(
                    controller: _stockCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: adminInputDecoration('e.g. 50'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: AdminFieldLabel(
                      label: 'Min Qty',
                      child: TextFormField(
                        controller: _minQtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: adminInputDecoration('Default: 1'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AdminFieldLabel(
                      label: 'Max Qty',
                      child: TextFormField(
                        controller: _maxQtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: adminInputDecoration('Optional'),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Active', style: AdminText.title),
                    Switch.adaptive(value: _active, activeThumbColor: kAdminPrimary, onChanged: (v) => setState(() => _active = v)),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: kMuted,
                            side: const BorderSide(color: kCardBorder),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          ),
                          child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kAdminPrimary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          ),
                          child: Text(isEdit ? 'Save' : 'Add', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const _PToggleRow(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => AdminCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AdminText.title),
            Switch.adaptive(
                value: value,
                activeThumbColor: kAdminPrimary,
                onChanged: onChanged),
          ],
        ),
      );
}
