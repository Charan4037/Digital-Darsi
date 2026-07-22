import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/admin_models.dart';
import 'admin_categories_screen.dart' show showCategoryPicker;

class AdminProductFormScreen extends StatefulWidget {
  final AdminProduct? product;
  final String? vendorName;
  const AdminProductFormScreen({super.key, this.product, this.vendorName});

  @override
  State<AdminProductFormScreen> createState() => _AdminProductFormScreenState();
}

class _AdminProductFormScreenState extends State<AdminProductFormScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _skuCtrl;
  late TextEditingController _vendorCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _salePriceCtrl;
  late TextEditingController _stockCtrl;
  late TextEditingController _shortDescCtrl;
  late TextEditingController _descCtrl;
  int? _selectedCategoryId;
  String? _selectedCategoryName;
  late bool _inStock;
  late bool _active;

  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
  bool _saving = false;
  String? _saveError;

  // Image state. `_pickedImageFile` is a locally-picked-but-not-yet-uploaded
  // file (create mode, where there's no product id to upload against yet —
  // it's uploaded right after the product is created, in _save()). In edit
  // mode a pick uploads immediately, so `_pickedImageFile` is only ever
  // transiently set there while the upload is in flight.
  File? _pickedImageFile;
  String? _currentImageUrl;
  int? _currentImageId;
  bool _imageBusy = false;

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
    _priceCtrl     = TextEditingController(text: p != null ? p.price.toStringAsFixed(0) : '');
    _salePriceCtrl = TextEditingController(
        text: p?.specialPrice != null ? p!.specialPrice!.toStringAsFixed(0) : '');
    _stockCtrl     = TextEditingController(text: p != null ? '${p.stockQty}' : '');
    _shortDescCtrl = TextEditingController(text: p?.shortDescription ?? '');
    _descCtrl      = TextEditingController(text: p?.description ?? '');
    _selectedCategoryId = p?.categoryId;
    _selectedCategoryName = p?.categoryName;
    _inStock = p?.inStock ?? true;
    _active  = p?.active ?? true;
    _currentImageUrl = p?.imageUrl;
    _currentImageId = p?.imageId;
    _loadCategories();
    if (p != null) _loadVariants();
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Variant', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Remove the "${variant.value}" variant? This deletes it permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE85C4B), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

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
      backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null || !mounted) return;
    final file = File(picked.path);

    if (widget.product == null) {
      // Create mode: no product id yet — stage locally, upload happens in _save().
      setState(() => _pickedImageFile = file);
      return;
    }

    setState(() => _imageBusy = true);
    try {
      final result = await _api.uploadProductImage(widget.product!.id, file);
      if (!mounted) return;
      setState(() {
        _currentImageId = result.imageId;
        _currentImageUrl = result.imageUrl;
        _pickedImageFile = null;
        _imageBusy = false;
      });
      _snack('Product image updated');
    } catch (e) {
      if (!mounted) return;
      setState(() => _imageBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _removeImage() async {
    if (_pickedImageFile != null && widget.product == null) {
      // Create mode, nothing uploaded yet — just drop the local staged file.
      setState(() => _pickedImageFile = null);
      return;
    }
    if (_currentImageId == null || widget.product == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Image', style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text('Remove this product\'s image?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE85C4B), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _imageBusy = true);
    try {
      await _api.deleteProductImage(widget.product!.id, _currentImageId!);
      if (!mounted) return;
      setState(() {
        _currentImageId = null;
        _currentImageUrl = null;
        _imageBusy = false;
      });
      _snack('Product image removed');
    } catch (e) {
      if (!mounted) return;
      setState(() => _imageBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _api.getCategories();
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

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _vendorCtrl.dispose();
    _priceCtrl.dispose();
    _salePriceCtrl.dispose();
    _stockCtrl.dispose();
    _shortDescCtrl.dispose();
    _descCtrl.dispose();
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
          inStock: _inStock,
          active: _active,
          shortDescription: _shortDescCtrl.text.trim(),
          description: _descCtrl.text.trim(),
        );
        // Image upload needs a real product id, which only exists after
        // create succeeds — upload the staged file now, before returning.
        if (_pickedImageFile != null) {
          try {
            final img = await _api.uploadProductImage(result.id, _pickedImageFile!);
            result.imageId = img.imageId;
            result.imageUrl = img.imageUrl;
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
          inStock: _inStock,
          active: _active,
          shortDescription: _shortDescCtrl.text.trim(),
          description: _descCtrl.text.trim(),
        );
        result.imageId = _currentImageId;
        result.imageUrl = _currentImageUrl;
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

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: kEyebrow),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kCardBorder)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kCardBorder)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kAdminPrimary, width: 1.5)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE85C4B))),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE85C4B))),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.product != null;

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(
          isEdit ? 'Edit Product' : 'Add Product',
          style: const TextStyle(
              fontSize: 17, fontWeight: FontWeight.w900, color: kInk),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary),
                  )
                : const Text('Save',
                    style: TextStyle(
                        color: kAdminPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE85C4B).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE85C4B).withValues(alpha: 0.3)),
                ),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: Color(0xFFE85C4B))),
              ),
              const SizedBox(height: 14),
            ],
            _PField(
              label: 'Product Image',
              child: _ImagePickerBox(
                pickedFile: _pickedImageFile,
                imageUrl: _currentImageUrl,
                busy: _imageBusy,
                onChange: _pickImage,
                onRemove: (_pickedImageFile != null || _currentImageUrl != null) ? _removeImage : null,
              ),
            ),
            const SizedBox(height: 14),
            _PField(
              label: 'Product Name *',
              child: TextFormField(
                controller: _nameCtrl,
                decoration: _dec('e.g. Telugu Grammar Book'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: _PField(
                  label: 'SKU *',
                  child: TextFormField(
                    controller: _skuCtrl,
                    decoration: _dec('e.g. DD-001'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _PField(
                  label: 'Vendor *',
                  child: TextFormField(
                    controller: _vendorCtrl,
                    readOnly: widget.vendorName != null,
                    style: TextStyle(
                        color:
                            widget.vendorName != null ? kEyebrow : kInk),
                    decoration: _dec('Vendor name'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            _PField(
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
                            onTap: () async {
                              final result = await showCategoryPicker(
                                context,
                                categories: _categories,
                                title: 'Select Category',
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
                                border: Border.all(color: state.hasError ? const Color(0xFFE85C4B) : kCardBorder),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedCategoryName ?? 'Select category',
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
                      Text(state.errorText!, style: const TextStyle(fontSize: 12, color: Color(0xFFE85C4B))),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _PField(
              label: 'Short Description',
              child: TextFormField(
                controller: _shortDescCtrl,
                maxLines: 2,
                decoration: _dec('One-line teaser shown under the product name'),
              ),
            ),
            const SizedBox(height: 14),
            _PField(
              label: 'Description',
              child: TextFormField(
                controller: _descCtrl,
                maxLines: 6,
                decoration: _dec('Full product description (HTML is supported — this is stored and rendered as-is)'),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: _PField(
                  label: 'Price (₹) *',
                  child: TextFormField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _dec('e.g. 299'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _PField(
                  label: 'Sale Price (₹)',
                  child: TextFormField(
                    controller: _salePriceCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _dec('Optional'),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            _PField(
              label: 'Stock Quantity *',
              child: TextFormField(
                controller: _stockCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _dec('e.g. 100'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            _PToggleRow(
              label: 'In Stock',
              value: _inStock,
              onChanged: (v) => setState(() => _inStock = v),
            ),
            const SizedBox(height: 10),
            _PToggleRow(
              label: 'Active / Visible',
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (isEdit) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  const Text('Variants', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
                  const Spacer(),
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
                Container(
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
                  child: const Text('No variants — e.g. different weights or sizes', style: TextStyle(fontSize: 12, color: kMuted)),
                )
              else
                ..._variants.map((v) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _VariantCard(
                        variant: v,
                        onEdit: () => _openVariantDialog(variant: v),
                        onDelete: () => _deleteVariant(v),
                      ),
                    )),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _ImagePickerBox extends StatelessWidget {
  final File? pickedFile;
  final String? imageUrl;
  final bool busy;
  final VoidCallback onChange;
  final VoidCallback? onRemove;
  const _ImagePickerBox({
    required this.pickedFile,
    required this.imageUrl,
    required this.busy,
    required this.onChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = pickedFile != null || (imageUrl != null && imageUrl!.isNotEmpty);

    Widget preview;
    if (busy) {
      preview = const Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary));
    } else if (pickedFile != null) {
      preview = Image.file(pickedFile!, fit: BoxFit.cover);
    } else if (imageUrl != null && imageUrl!.isNotEmpty) {
      preview = Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (ctx, error, stack) => const Icon(Icons.broken_image_rounded, size: 32, color: kEyebrow),
      );
    } else {
      preview = const Icon(Icons.add_photo_alternate_outlined, size: 32, color: kEyebrow);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: busy ? null : onChange,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kCardBorder),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: preview,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : onChange,
                icon: const Icon(Icons.upload_rounded, size: 14),
                label: Text(hasImage ? 'Change Image' : 'Upload Image', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kAdminPrimary,
                  side: const BorderSide(color: kAdminPrimary),
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (onRemove != null) ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: busy ? null : onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 14),
                  label: const Text('Remove', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE85C4B),
                    side: const BorderSide(color: Color(0xFFE85C4B)),
                    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              const Text('JPG or PNG, up to ~10MB', style: TextStyle(fontSize: 10, color: kMuted)),
            ],
          ),
        ),
      ],
    );
  }
}

class _VariantCard extends StatelessWidget {
  final AdminProductVariant variant;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _VariantCard({required this.variant, required this.onEdit, required this.onDelete});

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
          IconButton(onPressed: onEdit, icon: const Icon(Icons.edit_rounded, size: 17, color: kAdminPrimary), tooltip: 'Edit'),
          IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFE85C4B)), tooltip: 'Remove'),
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
  const _VariantFormResult({
    required this.value,
    this.label,
    required this.price,
    this.specialPrice,
    required this.stockQty,
    required this.active,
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
  late bool _active;

  @override
  void initState() {
    super.initState();
    final v = widget.variant;
    _valueCtrl = TextEditingController(text: v?.value ?? '');
    _labelCtrl = TextEditingController(text: v?.label ?? widget.defaultLabel);
    _priceCtrl = TextEditingController(text: v != null ? v.price.toStringAsFixed(0) : '');
    _salePriceCtrl = TextEditingController(text: v?.specialPrice != null ? v!.specialPrice!.toStringAsFixed(0) : '');
    _stockCtrl = TextEditingController(text: v != null ? '${v.stockQty}' : '0');
    _active = v?.active ?? true;
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _labelCtrl.dispose();
    _priceCtrl.dispose();
    _salePriceCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: kEyebrow),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kCardBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kCardBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kAdminPrimary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      );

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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.variant != null;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(isEdit ? 'Edit Variant' : 'Add Variant', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Value (e.g. "1kg") *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 4),
              TextFormField(
                controller: _valueCtrl,
                decoration: _dec('e.g. 1kg'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              const Text('Axis label (e.g. "Weight")', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 4),
              TextFormField(controller: _labelCtrl, decoration: _dec('e.g. Weight')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Price (₹) *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _dec('e.g. 200'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ]),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Sale Price (₹)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _salePriceCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _dec('Optional'),
                    ),
                  ]),
                ),
              ]),
              const SizedBox(height: 10),
              const Text('Stock Quantity *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 4),
              TextFormField(
                controller: _stockCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _dec('e.g. 50'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Active', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
                  Switch.adaptive(value: _active, activeThumbColor: kAdminPrimary, onChanged: (v) => setState(() => _active = v)),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(backgroundColor: kAdminPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text(isEdit ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}

class _PField extends StatelessWidget {
  final String label;
  final Widget child;
  const _PField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 6),
          child,
        ],
      );
}

class _PToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _PToggleRow(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kCardBorder)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: kInk)),
            Switch.adaptive(
                value: value,
                activeThumbColor: kAdminPrimary,
                onChanged: onChanged),
          ],
        ),
      );
}
