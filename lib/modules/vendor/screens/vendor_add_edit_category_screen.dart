import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';

class VendorAddEditCategoryScreen extends StatefulWidget {
  final VendorCategory? category;
  const VendorAddEditCategoryScreen({super.key, this.category});

  @override
  State<VendorAddEditCategoryScreen> createState() => _VendorAddEditCategoryScreenState();
}

class _VendorAddEditCategoryScreenState extends State<VendorAddEditCategoryScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _name;
  late TextEditingController _slug;
  late TextEditingController _description;
  late bool _active;
  bool _saving = false;
  bool _autoSlug = true;

  bool get _isEditing => widget.category != null;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _name = TextEditingController(text: c?.name ?? '');
    _slug = TextEditingController(text: c?.slug ?? '');
    _description = TextEditingController(text: c?.description ?? '');
    _active = c?.active ?? true;
    _autoSlug = !_isEditing;

    _name.addListener(_onNameChanged);
  }

  void _onNameChanged() {
    if (!_autoSlug) return;
    final slug = _name.text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '-');
    _slug.text = slug;
  }

  @override
  void dispose() {
    _name.dispose();
    _slug.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    await Future.delayed(const Duration(milliseconds: 400));

    final result = VendorCategory(
      id: widget.category?.id ?? (kVendorCategories.length + 100),
      name: _name.text.trim(),
      slug: _slug.text.trim(),
      description: _description.text.trim().isNotEmpty ? _description.text.trim() : null,
      active: _active,
      productCount: widget.category?.productCount ?? 0,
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
          _isEditing ? 'Edit Category' : 'Add Category',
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          children: [
            _buildCard(
              title: 'Category Info',
              children: [
                _buildField(
                  controller: _name,
                  label: 'Category Name',
                  hint: 'e.g. Grains & Cereals',
                  validator: (v) => v == null || v.trim().isEmpty ? 'Name is required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _slug,
                  onChanged: (_) => setState(() => _autoSlug = false),
                  style: const TextStyle(fontSize: 14, color: kInk, fontWeight: FontWeight.w600),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Slug is required';
                    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(v.trim())) return 'Only lowercase letters, numbers and -';
                    return null;
                  },
                  decoration: _inputDecoration('Slug').copyWith(
                    hintText: 'e.g. grains-cereals',
                    helperText: 'Auto-generated from name. You can edit.',
                    helperStyle: const TextStyle(fontSize: 10, color: kEyebrow),
                  ),
                ),
                const SizedBox(height: 14),
                _buildField(
                  controller: _description,
                  label: 'Description',
                  hint: 'Brief description of the category…',
                  maxLines: 3,
                ),
              ],
            ),
            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: kCardBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.visibility_rounded, size: 20, color: kMuted),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Active', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                        Text('Show this category to customers', style: TextStyle(fontSize: 11, color: kMuted)),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _active,
                    activeThumbColor: kEmerald,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                ],
              ),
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
                        _isEditing ? 'Update Category' : 'Add Category',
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
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kEmerald, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE85C4B))),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE85C4B))),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      validator: validator,
      style: const TextStyle(fontSize: 14, color: kInk, fontWeight: FontWeight.w600),
      decoration: _inputDecoration(label).copyWith(hintText: hint),
    );
  }
}
