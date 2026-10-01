import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/home_refresh_signal.dart';
import '../../../data/models/customer_profile_model.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/locale/locale_service.dart';
import '../../addresses/screens/address_book_screen.dart';
import '../../auth/screens/area_selection_screen.dart';
import '../../auth/screens/login_screen.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../../orders/screens/my_orders_screen.dart';
import '../../admin/screens/admin_area_gate_screen.dart';
import '../../vendor/screens/vendor_main_screen.dart';
import '../../wishlist/screens/wishlist_screen.dart';
import 'edit_profile_screen.dart';
import 'help_support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  CustomerProfile? _profile;
  String? _profileImagePath;
  bool _loading = true;
  String? _error;
  bool _isLoggedIn = false;
  String _appVersion = '';

  // Below this, a resume is treated as a quick app switch (e.g. checking a
  // notification) and skipped — only worth a refetch once the app was away
  // long enough for the profile fetch to plausibly have gone stale.
  static const _staleBackgroundThreshold = Duration(seconds: 20);
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final pausedAt = _pausedAt;
    _pausedAt = null;
    // Profile only ever fetched once in initState, with nothing to retrigger
    // it on resume — a request stuck (or failed) while backgrounded would
    // otherwise leave this screen on its loading/error state indefinitely.
    if (pausedAt != null &&
        DateTime.now().difference(pausedAt) >= _staleBackgroundThreshold) {
      _loadUserData();
    }
  }

  Future<void> _loadUserData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final packageInfo = await PackageInfo.fromPlatform();
      final isLoggedIn = prefs.getBool('is_logged_in') ?? false;
      final isGuest = prefs.getBool('is_guest') ?? false;
      final imagePath = prefs.getString('profile_image');
      final appVersion = 'v${packageInfo.version} (${packageInfo.buildNumber})';

      if (isLoggedIn && !isGuest) {
        final profile = await ApiService().getCustomerProfile();
        if (!mounted) return;

        if (profile == null) {
          // getCustomerProfile() returns null both on a real 401/403 and on
          // a transient failure. Tell them apart via the token store: if a
          // failed silent-refresh already wiped it (AuthStorage.clear()),
          // the session is genuinely dead and we must not render a stale
          // "logged in" card with a placeholder identity — fall back to the
          // logged-out view instead.
          final sessionAlive = await AuthStorage.instance.hasRefreshToken();
          if (!sessionAlive) {
            await prefs.setBool('is_logged_in', false);
            await prefs.remove('is_guest');
            setState(() {
              _isLoggedIn = false;
              _profileImagePath = imagePath;
              _appVersion = appVersion;
              _loading = false;
            });
            return;
          }

          setState(() {
            _loading = false;
            _error = 'We couldn\'t load your profile.';
          });
          return;
        }

        setState(() {
          _isLoggedIn = true;
          _profile = profile;
          _profileImagePath = imagePath;
          _appVersion = appVersion;
          _loading = false;
        });

        // Keep SharedPreferences in sync for other parts of the app
        await prefs.setString('user_name', profile.name);
        if (profile.email != null) await prefs.setString('user_email', profile.email!);
        if (profile.phone != null) {
          await prefs.setString('mobile_number', profile.phone!);
        }
        // Refresh the persisted admin flag so a server-side role change
        // takes effect without requiring a re-login.
        final wasAdmin = await AuthStorage.instance.getIsAdmin();
        await AuthStorage.instance.setIsAdmin(profile.isAdmin);
        // Newly-promoted admin: force an immediate re-registration so this
        // device also lands in admin_device_tokens without waiting for the
        // next login/app-resume/cart action to happen to trigger it.
        if (profile.isAdmin && !wasAdmin) {
          unawaited(PushNotificationService.instance.registerWithBackend(force: true));
        }
      } else {
        if (!mounted) return;
        setState(() {
          _isLoggedIn = false;
          _profileImagePath = imagePath;
          _appVersion = appVersion;
          _loading = false;
        });
      }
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
      setState(() {
        _profileImagePath = image.path;
      });
      CoreUtils.showSnackBar(context, 'Profile picture updated', backgroundColor: AppColors.successColor);
    }
  }

  Future<void> _openEditProfile() async {
    if (_profile == null) return;
    final updated = await Navigator.of(context, rootNavigator: true).push<CustomerProfile>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(profile: _profile!),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _profile = updated);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', updated.name);
      if (updated.email != null) await prefs.setString('user_email', updated.email!);
      if (updated.phone != null) {
        await prefs.setString('mobile_number', updated.phone!);
      }
      if (mounted) {
        CoreUtils.showSnackBar(context, 'Profile updated successfully', backgroundColor: AppColors.successColor);
      }
    }
  }

  Future<void> _openAreaSelection() async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => AreaSelectionScreen(
          canCancel: true,
          initialAreaId: _profile?.areaId,
          onDone: (ctx) {
            // The Home screen's product/category/banner data is all
            // area-scoped server-side — mark it dirty so it refetches
            // against the new area next time it's shown, same signal admin
            // screens already use after mutating data Home displays.
            HomeRefreshSignal.markDirty();
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
    // Refresh so the "Delivery area" row's value reflects whatever was just
    // picked, instead of waiting for the next full screen reload.
    _loadUserData();
  }

  Future<void> _logout() async {
    final confirmed = await CoreUtils.showConfirmationDialog(
      context,
      Loc.get('logout'),
      Loc.get('logout_confirm_message'),
      confirmLabel: Loc.get('logout'),
      danger: true,
    );
    if (confirmed) {
      try {
        await PushNotificationService.instance.unregisterFromBackend();
      } catch (_) {}
      try {
        await ApiService().auth.logout();
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      // prefs.clear() only wipes the persisted cart token — ApiService is a
      // singleton that also caches it in memory (_cartToken), so without
      // this the next login on this same app session keeps sending the old
      // token and can resolve to a stale/previous cart.
      await ApiService().clearCartToken();

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
      if (!mounted) return;
      CoreUtils.showSnackBar(context, Loc.get('logged_out_success'), backgroundColor: AppColors.successColor);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await CoreUtils.showConfirmationDialog(
      context,
      Loc.get('delete_account_title'),
      Loc.get('delete_account_message'),
      confirmLabel: Loc.get('delete_label'),
      danger: true,
    );
    if (!confirmed || _profile == null) return;

    setState(() => _loading = true);
    try {
      await ApiService().deleteAccount();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      CoreUtils.showSnackBar(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        backgroundColor: AppColors.errorColor,
      );
      return;
    }

    try {
      await PushNotificationService.instance.unregisterFromBackend();
    } catch (_) {}
    try {
      await ApiService().auth.logout();
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    // See _logout() above — the singleton's in-memory cart token cache
    // survives prefs.clear() and must be dropped explicitly so the next
    // account signed into on this device doesn't inherit this cart.
    await ApiService().clearCartToken();

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
    if (!mounted) return;
    CoreUtils.showSnackBar(
        context, Loc.get('account_deleted_success'),
        backgroundColor: AppColors.successColor);
  }

  void _goToLogin() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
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

    if (!_isLoggedIn) {
      return _buildGuestView();
    }

    return ColoredBox(
      color: kPageBg,
      child: ValueListenableBuilder<String>(
        valueListenable: LocaleService.notifier,
        builder: (context, currentLang, _) {
          return SafeArea(
            bottom: false,
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                // Title
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    Loc.get('profile_title'),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                    ),
                  ),
                ),

                // Header User Card
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Card(
                    color: Colors.white,
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          Stack(
                            children: [
                              GestureDetector(
                                onTap: _pickImage,
                                child: Container(
                                  width: 100,
                                  height: 100,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF81C784), Color(0xFF109D59)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.1),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: _profileImagePath != null &&
                                          _profileImagePath!.isNotEmpty
                                      ? ClipOval(
                                          child: Image.file(
                                            File(_profileImagePath!),
                                            width: 100,
                                            height: 100,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stackTrace) =>
                                                const Text("👤", style: TextStyle(fontSize: 48)),
                                          ),
                                        )
                                      : const Text("👤", style: TextStyle(fontSize: 48)),
                                ),
                              ),
                              // Edit icon badge
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: GestureDetector(
                                  onTap: _openEditProfile,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: kEmerald,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: kEmerald.withValues(alpha: 0.3),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.edit_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  _profile?.name ?? '',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: kInk,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: _openEditProfile,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: kPillBg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: kCardBorder),
                                  ),
                                  child: const Icon(
                                    Icons.edit_rounded,
                                    size: 14,
                                    color: kMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          if (_profile?.email != null && _profile!.email!.isNotEmpty)
                            Text(
                              _profile!.email!,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: kMuted.withValues(alpha: 0.8),
                              ),
                            ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16.0),
                            child: Divider(height: 1, color: kCardBorder),
                          ),
                          if (_profile?.phone != null && _profile!.phone!.isNotEmpty) ...[
                            _buildInfoRow(
                              icon: Icons.phone_rounded,
                              label: 'Mobile Number',
                              value: _profile!.phone!,
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_profile?.email != null && _profile!.email!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _buildInfoRow(
                              icon: Icons.mail_outline_rounded,
                              label: 'Email Address',
                              value: _profile!.email!,
                            ),
                          ],
                          if (_profile?.gender != null && _profile!.gender!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _buildInfoRow(
                              icon: Icons.wc_rounded,
                              label: 'Gender',
                              value: _profile!.gender!,
                            ),
                          ],
                          if (_profile?.dateOfBirth != null && _profile!.dateOfBirth!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _buildInfoRow(
                              icon: Icons.cake_outlined,
                              label: 'Date of Birth',
                              value: _formatDob(_profile!.dateOfBirth!),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                // Language Selection Card
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Card(
                    color: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text("🌐", style: TextStyle(fontSize: 16)),
                              const SizedBox(width: 8),
                              Text(
                                Loc.get('language'),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: kInk,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildLanguageChip(
                                  label: 'English',
                                  isSelected: currentLang == 'en',
                                  onTap: () {
                                    if (currentLang != 'en') {
                                      LocaleService.set('en');
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildLanguageChip(
                                  label: 'తెలుగు (Telugu)',
                                  isSelected: currentLang == 'te',
                                  onTap: () {
                                    if (currentLang != 'te') {
                                      LocaleService.set('te');
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Action Card
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Card(
                    color: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        if (_profile?.isAdmin == true) ...[
                          _buildAdminRow(context),
                          const Divider(height: 1, color: kCardBorder),
                        ],
                        // Vendor Dashboard temporarily hidden from Profile.
                        // _buildVendorRow(context),
                        // const Divider(height: 1, color: kCardBorder),
                        _buildStandardRow(
                          title: Loc.get('wishlist'),
                          icon: Icons.favorite_rounded,
                          onTap: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(builder: (_) => const WishlistScreen()),
                          ),
                        ),
                        const Divider(height: 1, color: kCardBorder),
                        _buildStandardRow(
                          title: Loc.get('my_orders'),
                          icon: Icons.receipt_long_rounded,
                          onTap: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(builder: (_) => const MyOrdersScreen()),
                          ),
                        ),
                        const Divider(height: 1, color: kCardBorder),
                        _buildStandardRow(
                          title: Loc.get('my_addresses'),
                          icon: Icons.location_on_rounded,
                          onTap: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(builder: (_) => const AddressBookScreen()),
                          ),
                        ),
                        // Admin/Super Admin only — regular customers set
                        // their area once at signup and don't get a casual
                        // "change area" affordance in Profile.
                        if (_profile?.isAdmin == true) ...[
                          const Divider(height: 1, color: kCardBorder),
                          _buildStandardRow(
                            title: Loc.get('delivery_area'),
                            icon: Icons.map_outlined,
                            onTap: _openAreaSelection,
                            valueText: _profile?.areaName,
                          ),
                        ],
                        const Divider(height: 1, color: kCardBorder),
                        _buildStandardRow(
                          title: Loc.get('help_support'),
                          icon: Icons.help_outline_rounded,
                          onTap: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                          ),
                        ),
                        const Divider(height: 1, color: kCardBorder),
                        _buildStandardRow(
                          title: Loc.get('delete_my_account'),
                          icon: Icons.delete_outline_rounded,
                          onTap: _deleteAccount,
                        ),
                      ],
                    ),
                  ),
                ),

                // Logout Button
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _logout,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDB4437),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.exit_to_app_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            Loc.get('logout').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // App Version
                _buildVersionFooter(),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatDob(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  Widget _buildGuestView() {
    return ColoredBox(
      color: kPageBg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Loc.get('profile_title'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: kInk,
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kPillBg,
                        border: Border.all(color: kCardBorder, width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.person_outline_rounded,
                        size: 60,
                        color: kMuted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'You are not logged in',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Please log in to view your profile,\norders, wishlist and more.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: kMuted.withValues(alpha: 0.8),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _goToLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kEmerald,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.login_rounded, color: Colors.white, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'LOGIN',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Card(
                color: Colors.white,
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: _buildStandardRow(
                  title: 'Help & Support',
                  icon: Icons.help_outline_rounded,
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildVersionFooter(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVersionFooter() {
    return Center(
      child: Text(
        'DarsiOnlineStore $_appVersion',
        style: TextStyle(
          fontSize: 12,
          color: kMuted.withValues(alpha: 0.6),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: kPillBg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: kMuted),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  color: kEyebrow,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: kInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLanguageChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: isSelected ? kEmerald : kPillBg,
          borderRadius: BorderRadius.circular(12),
          border: isSelected ? null : Border.all(color: kCardBorder, width: 0.8),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: kEmerald.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isSelected) ...[
              const Icon(Icons.check_rounded, color: Colors.white, size: 16),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : kInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminRow(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const AdminAreaGateScreen()),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF4338CA), Color(0xFF6366F1)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.admin_panel_settings_rounded, size: 16, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      Loc.get('admin_dashboard'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.keyboard_arrow_right_rounded, color: kMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildVendorRow(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const VendorMainScreen()),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF059669), Color(0xFF10B981)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.storefront_rounded, size: 16, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Vendor Dashboard',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.keyboard_arrow_right_rounded, color: kMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardRow({
    required String title,
    required IconData icon,
    VoidCallback? onTap,
    String? valueText,
  }) {
    final hasValue = valueText != null && valueText.isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(icon, size: 20, color: kMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: kInk,
                          ),
                        ),
                        if (hasValue) ...[
                          const SizedBox(height: 2),
                          Text(
                            valueText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: kMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_right_rounded,
              color: kMuted,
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
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
        child: Column(
          children: [
            const ShimmerBox(width: 160, height: 28, radius: 6),
            const SizedBox(height: 22),
            const ShimmerBox(width: double.infinity, height: 240, radius: 20),
            const SizedBox(height: 18),
            const ShimmerBox(width: double.infinity, height: 110, radius: 16),
            const SizedBox(height: 18),
            const ShimmerBox(width: double.infinity, height: 220, radius: 16),
          ],
        ),
      ),
    );
  }
}
