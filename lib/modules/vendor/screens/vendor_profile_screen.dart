import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/vendor_models.dart';

class VendorProfileScreen extends StatefulWidget {
  const VendorProfileScreen({super.key});

  @override
  State<VendorProfileScreen> createState() => _VendorProfileScreenState();
}

class _VendorProfileScreenState extends State<VendorProfileScreen> {
  VendorStore _store = kVendorStore;
  bool _togglingStore = false;

  Future<void> _toggleStoreStatus() async {
    setState(() => _togglingStore = true);
    // TODO: call API to toggle store active/inactive
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() {
      _store = _store.copyWith(isActive: !_store.isActive);
      _togglingStore = false;
    });
    _showSnack(
      _store.isActive ? 'Store is now Active' : 'Store is now Inactive',
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  void _openEditStore() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditStoreSheet(
        store: _store,
        onSaved: (updated) {
          setState(() => _store = updated);
          _showSnack('Store profile updated');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            _buildAppBar(),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const SizedBox(height: 16),
                  _buildStoreCard(),
                  const SizedBox(height: 20),
                  _buildSectionLabel('Store Details'),
                  const SizedBox(height: 12),
                  _buildDetailsCard(),
                  const SizedBox(height: 20),
                  _buildSectionLabel('Store Stats'),
                  const SizedBox(height: 12),
                  _buildStatsRow(),
                  const SizedBox(height: 32),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      backgroundColor: kPageBg,
      elevation: 0,
      pinned: true,
      automaticallyImplyLeading: false,
      title: const Text(
        'Store Profile',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: kInk,
        ),
      ),
      actions: [
        IconButton(
          onPressed: _openEditStore,
          icon: const Icon(Icons.edit_outlined, color: kEmerald),
          tooltip: 'Edit Store',
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildStoreCard() {
    final isActive = _store.isActive;
    final color = isActive ? kEmerald : const Color(0xFFE65100);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isActive
              ? const [Color(0xFF059669), Color(0xFF10B981)]
              : const [Color(0xFFE65100), Color(0xFFFF7043)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.30),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Store logo / avatar
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _store.storeName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline,
                          color: Colors.white70,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _store.ownerName,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Active / Inactive toggle
              _togglingStore
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : GestureDetector(
                      onTap: _toggleStoreStatus,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 50,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(
                                alpha: isActive ? 0.3 : 0.15,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.6),
                                width: 1.5,
                              ),
                            ),
                            child: Stack(
                              children: [
                                AnimatedPositioned(
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeInOut,
                                  left: isActive ? 22 : 2,
                                  top: 2,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isActive ? 'Active' : 'Inactive',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
            ],
          ),
          if (_store.description != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              height: 1,
              color: Colors.white.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 14),
            Text(
              _store.description!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 13,
                fontWeight: FontWeight.w400,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        children: [
          if (_store.phone != null) ...[
            _infoRow(Icons.phone_outlined, 'Phone', _store.phone!),
            const SizedBox(height: 16),
            _divider(),
            const SizedBox(height: 16),
          ],
          if (_store.email != null) ...[
            _infoRow(Icons.email_outlined, 'Email', _store.email!),
            const SizedBox(height: 16),
            _divider(),
            const SizedBox(height: 16),
          ],
          if (_store.address != null)
            _infoRow(Icons.location_on_outlined, 'Address', _store.address!),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: kEmerald.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: kEmerald),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: kMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  color: kInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _divider() => Container(height: 1, color: kCardBorder);

  Widget _buildStatsRow() {
    return Row(
      children: [
        _statChip(
          Icons.star_rounded,
          kVendorStats.avgRating.toStringAsFixed(1),
          'Avg Rating',
          const Color(0xFFF59E0B),
        ),
        const SizedBox(width: 12),
        _statChip(
          Icons.rate_review_outlined,
          '${kVendorStats.totalReviews}',
          'Reviews',
          kEmerald,
        ),
        const SizedBox(width: 12),
        _statChip(
          Icons.inventory_2_outlined,
          '${kVendorStats.totalProducts}',
          'Products',
          const Color(0xFF7C3AED),
        ),
        const SizedBox(width: 12),
        _statChip(
          Icons.receipt_long_outlined,
          '${kVendorStats.totalOrders}',
          'Orders',
          const Color(0xFF0284C7),
        ),
      ],
    );
  }

  Widget _statChip(IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kCardBorder),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: kEyebrow,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: kEyebrow,
        letterSpacing: 0.5,
      ),
    );
  }
}

// ── Edit Store Bottom Sheet ───────────────────────────────────────────────────

class _EditStoreSheet extends StatefulWidget {
  final VendorStore store;
  final void Function(VendorStore updated) onSaved;
  const _EditStoreSheet({required this.store, required this.onSaved});

  @override
  State<_EditStoreSheet> createState() => _EditStoreSheetState();
}

class _EditStoreSheetState extends State<_EditStoreSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _storeName;
  late final TextEditingController _ownerName;
  late final TextEditingController _description;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _storeName = TextEditingController(text: widget.store.storeName);
    _ownerName = TextEditingController(text: widget.store.ownerName);
    _description = TextEditingController(text: widget.store.description ?? '');
    _phone = TextEditingController(text: widget.store.phone ?? '');
    _email = TextEditingController(text: widget.store.email ?? '');
    _address = TextEditingController(text: widget.store.address ?? '');
  }

  @override
  void dispose() {
    _storeName.dispose();
    _ownerName.dispose();
    _description.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    // TODO: call API to save store details
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    final updated = widget.store.copyWith(
      storeName: _storeName.text.trim(),
      ownerName: _ownerName.text.trim(),
      description: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      address: _address.text.trim().isEmpty ? null : _address.text.trim(),
    );
    Navigator.pop(context);
    widget.onSaved(updated);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    // System gesture/nav bar inset — added on top of the keyboard inset so
    // the "Save Changes" button never sits flush against it when the
    // keyboard is closed.
    final safeAreaBottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom + safeAreaBottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text(
              'Edit Store Profile',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            const SizedBox(height: 20),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  _field('Store Name', _storeName, required: true),
                  const SizedBox(height: 14),
                  _field('Owner / Contact Person', _ownerName, required: true),
                  const SizedBox(height: 14),
                  _field('Description', _description, maxLines: 3),
                  const SizedBox(height: 14),
                  _field('Phone', _phone, keyboardType: TextInputType.phone),
                  const SizedBox(height: 14),
                  _field(
                    'Email',
                    _email,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 14),
                  _field('Address', _address, maxLines: 2),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kEmerald,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl, {
    bool required = false,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kCardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kCardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kEmerald, width: 1.8),
        ),
      ),
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
          : null,
    );
  }
}
