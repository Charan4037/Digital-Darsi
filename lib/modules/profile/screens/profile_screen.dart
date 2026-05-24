import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/api_service.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/core/core.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/locale/locale_service.dart';
import '../../addresses/screens/address_book_screen.dart';
import '../../auth/screens/login_screen.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kEmeraldDark, kPageBg, kInk, kCardBorder, kEyebrow,
        kMuted, kPillBg, kRedBadge, kBlueAccent, kAmberAccent;
import '../../orders/screens/my_orders_screen.dart';
import '../../wishlist/bloc/wishlist_bloc.dart';
import '../../wishlist/bloc/wishlist_state.dart';
import '../../wishlist/screens/wishlist_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({Key? key}) : super(key: key);

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _mobileNumber;
  String? _email;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _mobileNumber = prefs.getString('mobile_number') ?? '+91 1234567890';
        _email = prefs.getString('user_email') ?? 'john.doe@example.com';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('profile_image', image.path);
      if (!mounted) return;
      CoreUtils.showSnackBar(context, 'Profile picture updated');
    }
  }

  Future<void> _logout() async {
    final confirmed = await CoreUtils.showConfirmationDialog(
      context,
      'Deactivate session',
      'Are you sure you want to logout?',
    );
    if (confirmed) {
      // Order matters: drop the FCM token + revoke the refresh token while
      // we still have credentials, then clear local prefs. If we wiped
      // prefs first the auth-gated DELETE /devices call would 401.
      try {
        await PushNotificationService.instance.unregisterFromBackend();
      } catch (_) {}
      try {
        await ApiService().auth.logout();
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
      if (!mounted) return;
      CoreUtils.showSnackBar(context, 'Logged out successfully');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(color: kPageBg, child: const _ProfileShimmer());
    }
    if (_error != null) {
      return Container(
        color: kPageBg,
        child: SafeArea(
          child: ErrorStateView(
            message: 'We couldn\'t load your profile.',
            onRetry: _loadUserData,
          ),
        ),
      );
    }

    return Container(
      color: kPageBg,
      child: Stack(
        children: [
          _buildEmeraldStrip(),
          SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const BouncingScrollPhysics(),
              children: [
                const SizedBox(height: 22),
                _buildHeaderTitle(),
                const SizedBox(height: 22),
                _buildStatsRow(),
                const SizedBox(height: 18),
                _buildContactCards(),
                const SizedBox(height: 22),
                _buildSectionHeading('PREFERENCES & SETTINGS'),
                const SizedBox(height: 12),
                _buildMenuCard(),
                const SizedBox(height: 14),
                _buildHelpSupportCard(),
                const SizedBox(height: 14),
                _buildLogoutButton(),
                const SizedBox(height: 14),
                _buildVersionLabel(),
                const SizedBox(height: 26),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── EMERALD STRIP ───────────────────────────────────────────────
  Widget _buildEmeraldStrip() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        height: 160,
        decoration: const BoxDecoration(
          color: kEmerald,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
      ),
    );
  }

  Widget _buildHeaderTitle() {
    return GestureDetector(
      onTap: _pickImage,
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'MY ACCOUNT',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 4.5,
          ),
        ),
      ),
    );
  }

  // ── STATS ROW ───────────────────────────────────────────────────
  Widget _buildStatsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _StatTile(
              icon: Icons.inventory_2_rounded,
              iconColor: kBlueAccent,
              value: '24',
              label: 'ORDERS',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: BlocBuilder<WishlistBloc, WishlistState>(
              builder: (context, wishState) => GestureDetector(
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(builder: (_) => const WishlistScreen()),
                ),
                child: _StatTile(
                  icon: Icons.favorite_rounded,
                  iconColor: kRedBadge,
                  value: '${wishState.items.length}',
                  label: 'SAVED',
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _StatTile(
              icon: Icons.star_rounded,
              iconColor: kAmberAccent,
              value: '450',
              label: 'POINTS',
            ),
          ),
        ],
      ),
    );
  }

  // ── CONTACT CARDS ───────────────────────────────────────────────
  Widget _buildContactCards() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          _ContactRowCard(
            icon: Icons.phone_rounded,
            label: 'PRIMARY CONTACT',
            value: _mobileNumber ?? '+91 1234567890',
          ),
          const SizedBox(height: 12),
          _ContactRowCard(
            icon: Icons.mail_outline_rounded,
            label: 'EMAIL ADDRESS',
            value: _email ?? 'john.doe@example.com',
          ),
        ],
      ),
    );
  }

  // ── SECTION HEADING ─────────────────────────────────────────────
  Widget _buildSectionHeading(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: kEyebrow,
          letterSpacing: 2.4,
        ),
      ),
    );
  }

  // ── MENU CARD ───────────────────────────────────────────────────
  Widget _buildMenuCard() {
    final items = <_MenuEntry>[
      _MenuEntry(
        icon: Icons.description_outlined,
        title: 'EDIT PROFILE',
        subtitle: 'Name, Email, Bio',
      ),
      _MenuEntry(
        icon: Icons.location_on_outlined,
        title: 'MY ADDRESSES',
        subtitle: 'Home, Office, Others',
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => const AddressBookScreen()),
        ),
      ),
      _MenuEntry(
        icon: Icons.shopping_bag_outlined,
        title: 'MY ORDERS',
        subtitle: 'Track and reorder',
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => const MyOrdersScreen()),
        ),
      ),
      _MenuEntry(
        icon: Icons.favorite_rounded,
        title: 'MY WISHLIST',
        subtitle: 'Saved products',
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => const WishlistScreen()),
        ),
      ),
      _MenuEntry(
        icon: Icons.credit_card_rounded,
        title: 'PAYMENTS',
        subtitle: 'Saved Cards, UPI',
      ),
      _MenuEntry(
        icon: Icons.language_rounded,
        title: 'LANGUAGE',
        subtitle: _languageSubtitle(),
        onTap: _openLanguagePicker,
      ),
      _MenuEntry(
        icon: Icons.notifications_none_rounded,
        title: 'NOTIFICATIONS',
        subtitle: 'Alerts, Best Offers',
      ),
      _MenuEntry(
        icon: Icons.settings_rounded,
        title: 'APP SETTINGS',
        subtitle: 'Privacy, Theme',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kCardBorder, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: kInk.withValues(alpha: 0.04),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                const Divider(
                    height: 1, color: Color(0xFFF1F5F9), indent: 62),
              _MenuRow(entry: items[i]),
            ],
          ],
        ),
      ),
    );
  }

  String _languageSubtitle() {
    final current = LocaleService.notifier.value;
    final names = LocaleService.supported
        .map(LocaleService.displayName)
        .toList();
    if (names.length <= 1) return LocaleService.displayName(current);
    // "English, Telugu" style — current first.
    final ordered = [
      LocaleService.displayName(current),
      ...names.where((n) => n != LocaleService.displayName(current)),
    ];
    return ordered.take(2).join(', ');
  }

  void _openLanguagePicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: ValueListenableBuilder<String>(
            valueListenable: LocaleService.notifier,
            builder: (_, current, __) {
              return Padding(
                padding:
                    const EdgeInsets.fromLTRB(22, 20, 22, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: kCardBorder,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'LANGUAGE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: kBlueAccent,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Choose your preferred language',
                      style: TextStyle(
                        fontSize: 13,
                        color: kMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final code in LocaleService.supported)
                      _LanguageOptionRow(
                        code: code,
                        selected: current == code,
                        onTap: current == code
                            ? null
                            : () async {
                                await LocaleService.set(code);
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                              },
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ── HELP & SUPPORT ──────────────────────────────────────────────
  Widget _buildHelpSupportCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {},
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: kCardBorder, width: 0.8),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: kPillBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.help_outline_rounded,
                      color: kMuted, size: 19),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    'HELP & SUPPORT CENTER',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded,
                    size: 13, color: kEyebrow),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── LOGOUT ──────────────────────────────────────────────────────
  Widget _buildLogoutButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 60,
        child: ElevatedButton(
          onPressed: _logout,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFEF2F2),
            foregroundColor: kRedBadge,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                color: kRedBadge.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, size: 18),
              SizedBox(width: 10),
              Text(
                'DEACTIVATE AND LOGOUT',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVersionLabel() {
    return const Center(
      child: Text(
        'DIGITAL DARSI V2.4.0',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: kEyebrow,
          letterSpacing: 2.0,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  Helpers
// ════════════════════════════════════════════════════════════════

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, size: 22, color: iconColor),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: kInk,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              color: kEyebrow,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRowCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ContactRowCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kPillBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 19, color: kMuted),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: kBlueAccent,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 13, color: kEyebrow),
        ],
      ),
    );
  }
}

class _MenuEntry {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  _MenuEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });
}

class _MenuRow extends StatelessWidget {
  final _MenuEntry entry;
  const _MenuRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: entry.onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: kPillBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(entry.icon, size: 17, color: kMuted),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: kBlueAccent,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded,
                size: 13, color: kEyebrow),
          ],
        ),
      ),
    );
  }
}

class _LanguageOptionRow extends StatelessWidget {
  final String code;
  final bool selected;
  final VoidCallback? onTap;

  const _LanguageOptionRow({
    required this.code,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: selected
                    ? kEmerald.withValues(alpha: 0.12)
                    : kPillBg,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Text(
                code.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                  color: selected ? kEmeraldDark : kMuted,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                LocaleService.displayName(code),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: selected ? kEmerald : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? kEmerald : const Color(0xFFCBD5E1),
                  width: 1.8,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check_rounded,
                      size: 14, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileShimmer extends StatelessWidget {
  const _ProfileShimmer();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 80, 16, 30),
        child: Column(
          children: [
            const ShimmerBox(
                width: 160, height: 18, radius: 6),
            const SizedBox(height: 22),
            Row(
              children: List.generate(
                3,
                (i) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 12),
                    child: const ShimmerBox(
                      width: double.infinity,
                      height: 96,
                      radius: 22,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const ShimmerBox(
                width: double.infinity, height: 72, radius: 22),
            const SizedBox(height: 12),
            const ShimmerBox(
                width: double.infinity, height: 72, radius: 22),
            const SizedBox(height: 22),
            const ShimmerBox(
                width: double.infinity, height: 320, radius: 22),
          ],
        ),
      ),
    );
  }
}
