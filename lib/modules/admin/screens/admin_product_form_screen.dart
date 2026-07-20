import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow;
import '../models/admin_models.dart';

class AdminProductFormScreen extends StatefulWidget {
  final AdminProduct? product;
  final String? vendorName;
  const AdminProductFormScreen({super.key, this.product, this.vendorName});

  @override
  State<AdminProductFormScreen> createState() => _AdminProductFormScreenState();
}

class _AdminProductFormScreenState extends State<AdminProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _skuCtrl;
  late TextEditingController _vendorCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _salePriceCtrl;
  late TextEditingController _stockCtrl;
  String? _selectedCategory;
  late bool _inStock;
  late bool _active;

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
    _selectedCategory = p?.categoryName;
    _inStock = p?.inStock ?? true;
    _active  = p?.active ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _vendorCtrl.dispose();
    _priceCtrl.dispose();
    _salePriceCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final p   = widget.product;
    final qty = int.tryParse(_stockCtrl.text.trim()) ?? 0;
    final result = AdminProduct(
      id:           p?.id ?? DateTime.now().millisecondsSinceEpoch,
      sku:          _skuCtrl.text.trim(),
      name:         _nameCtrl.text.trim(),
      price:        double.parse(_priceCtrl.text.trim()),
      specialPrice: _salePriceCtrl.text.trim().isEmpty
          ? null
          : double.tryParse(_salePriceCtrl.text.trim()),
      categoryName: _selectedCategory!,
      vendorName:   _vendorCtrl.text.trim(),
      inStock:      _inStock,
      stockQty:     qty,
      avgRating:    p?.avgRating ?? 0.0,
      reviewsCount: p?.reviewsCount ?? 0,
      active:       _active,
    );
    Navigator.pop(context, result);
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
    final cats = kAdminCategories.map((c) => c.name).toList();
    if (_selectedCategory != null && !cats.contains(_selectedCategory)) {
      cats.add(_selectedCategory!);
    }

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
            onPressed: _save,
            child: const Text('Save',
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
              child: DropdownButtonFormField<String>(
                initialValue:
                    cats.contains(_selectedCategory) ? _selectedCategory : null,
                isExpanded: true,
                decoration: _dec('Select category'),
                items: cats
                    .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCategory = v),
                validator: (v) => v == null ? 'Category is required' : null,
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
            const SizedBox(height: 24),
          ],
        ),
      ),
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
