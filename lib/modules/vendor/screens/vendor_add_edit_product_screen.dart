import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';

/// Formats a price for an editable numeric text field without losing a
/// fractional part (e.g. 90.5) — a flat `toStringAsFixed(0)` would silently
/// round it away, and `formatInr` isn't usable here since it prepends a
/// currency symbol that this plain numeric field can't parse back.
String _fmtEditablePrice(double price) =>
    price == price.truncateToDouble() ? price.toStringAsFixed(0) : price.toString();

class VendorAddEditProductScreen extends StatefulWidget {
  final VendorProduct? product;
  const VendorAddEditProductScreen({super.key, this.product});

  @override
  State<VendorAddEditProductScreen> createState() => _VendorAddEditProductScreenState();
}

class _VendorAddEditProductScreenState extends State<VendorAddEditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _name;
  late TextEditingController _sku;
  late TextEditingController _description;
  late TextEditingController _price;
  late TextEditingController _specialPrice;
  late TextEditingController _stockQty;
  late bool _inStock;
  late String _selectedCategory;
  bool _saving = false;

  bool get _isEditing => widget.product != null;

  final _categories = [
    'Grains & Cereals',
    'Oils & Ghee',
    'Spices',
    'Pulses & Lentils',
    'Flours & Mixes',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _sku = TextEditingController(text: p?.sku ?? '');
    _description = TextEditingController(text: p?.description ?? '');
    _price = TextEditingController(text: p != null ? _fmtEditablePrice(p.price) : '');
    _specialPrice = TextEditingController(text: p?.specialPrice != null ? _fmtEditablePrice(p!.specialPrice!) : '');
    _stockQty = TextEditingController(text: p != null ? p.stockQty.toString() : '');
    _inStock = p?.inStock ?? true;
    _selectedCategory = p?.categoryName ?? _categories.first;
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _description.dispose();
    _price.dispose();
    _specialPrice.dispose();
    _stockQty.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    // Simulate API delay
    await Future.delayed(const Duration(milliseconds: 500));

    final result = VendorProduct(
      id: widget.product?.id ?? (kVendorProducts.length + 100),
      sku: _sku.text.trim(),
      name: _name.text.trim(),
      description: _description.text.trim().isNotEmpty ? _description.text.trim() : null,
      price: double.parse(_price.text.trim()),
      specialPrice: _specialPrice.text.trim().isNotEmpty ? double.tryParse(_specialPrice.text.trim()) : null,
      inStock: _inStock,
      stockQty: int.tryParse(_stockQty.text.trim()) ?? 0,
      categoryName: _selectedCategory,
      avgRating: widget.product?.avgRating ?? 0,
      reviewsCount: widget.product?.reviewsCount ?? 0,
    );

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: kInk),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          _isEditing ? 'Edit Product' : 'Add Product',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
        ),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kEmerald)),
            )
          else
            TextButton(
              onPressed: _save,
              child: const Text('Save', style: TextStyle(color: kEmerald, fontSize: 15, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          children: [
            // Image picker placeholder
            GestureDetector(
              onTap: () {},
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kCardBorder, style: BorderStyle.solid),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_rounded, size: 40, color: kEyebrow.withValues(alpha: 0.6)),
                    const SizedBox(height: 8),
                    const Text('Tap to add product image', style: TextStyle(fontSize: 13, color: kMuted, fontWeight: FontWeight.w500)),
                    const Text('(Coming soon)', style: TextStyle(fontSize: 11, color: kEyebrow)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            _buildCard(
              title: 'Basic Information',
              children: [
                _buildField(
                  controller: _name,
                  label: 'Product Name',
                  hint: 'e.g. Organic Basmati Rice 1kg',
                  validator: (v) => v == null || v.trim().isEmpty ? 'Name is required' : null,
                ),
                const SizedBox(height: 14),
                _buildField(
                  controller: _sku,
                  label: 'SKU',
                  hint: 'e.g. DD-001',
                  validator: (v) => v == null || v.trim().isEmpty ? 'SKU is required' : null,
                ),
                const SizedBox(height: 14),
                _buildField(
                  controller: _description,
                  label: 'Description',
                  hint: 'Brief product description…',
                  maxLines: 3,
                ),
              ],
            ),
            const SizedBox(height: 16),

            _buildCard(
              title: 'Category',
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: _inputDecoration('Category'),
                  dropdownColor: Colors.white,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: kMuted),
                  style: const TextStyle(fontSize: 14, color: kInk, fontWeight: FontWeight.w600),
                  items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() => _selectedCategory = v ?? _categories.first),
                ),
              ],
            ),
            const SizedBox(height: 16),

            _buildCard(
              title: 'Pricing',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _price,
                        label: 'MRP (₹)',
                        hint: '0',
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (double.tryParse(v) == null) return 'Invalid';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        controller: _specialPrice,
                        label: 'Sale Price (₹)',
                        hint: 'Optional',
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final sp = double.tryParse(v);
                          final p = double.tryParse(_price.text);
                          if (sp == null) return 'Invalid';
                          if (p != null && sp >= p) return 'Must be < MRP';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            _buildCard(
              title: 'Inventory',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _stockQty,
                        label: 'Stock Quantity',
                        hint: '0',
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (int.tryParse(v) == null) return 'Invalid';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Column(
                      children: [
                        const Text('In Stock', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kMuted)),
                        const SizedBox(height: 4),
                        Switch.adaptive(
                          value: _inStock,
                          activeThumbColor: kEmerald,
                          onChanged: (v) => setState(() => _inStock = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 28),

            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kEmerald,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: _saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(
                        _isEditing ? 'Update Product' : 'Add Product',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildCard({required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kEyebrow)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 13, color: kMuted, fontWeight: FontWeight.w500),
      filled: true,
      fillColor: kPillBg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kCardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kCardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kEmerald, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE85C4B)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE85C4B)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(fontSize: 14, color: kInk, fontWeight: FontWeight.w600),
      decoration: _inputDecoration(label).copyWith(hintText: hint),
    );
  }
}
