import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/api_service.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/constants/string_constants.dart';
import '../../../utils/core/core.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/locale/locale_service.dart';
import '../../../utils/theme/app_colors.dart';
import '../../addresses/screens/address_book_screen.dart';
import '../../auth/screens/login_screen.dart';
import '../../orders/screens/my_orders_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({Key? key}) : super(key: key);

  @override
  _ProfileScreenState createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _userName;
  String? _mobileNumber;
  String? _email;
  String? _profileImage;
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
        _userName = prefs.getString('user_name') ?? 'John Doe';
        _mobileNumber = prefs.getString('mobile_number') ?? '+91 1234567890';
        _email = prefs.getString('user_email') ?? 'john.doe@example.com';
        _profileImage = prefs.getString('profile_image');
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
      setState(() {
        _profileImage = image.path;
      });
      CoreUtils.showSnackBar(context, 'Profile picture updated');
    }
  }

  Future<void> _logout() async {
    final confirmed = await CoreUtils.showConfirmationDialog(
      context,
      'Logout',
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

      CoreUtils.showSnackBar(context, 'Logged out successfully');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          StringConstants.profile,
          style: TextStyle(
            color: AppColors.textColor,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: _loading
          ? const _ProfileShimmer()
          : _error != null
              ? ErrorStateView(
                  message: 'We couldn\'t load your profile.',
                  onRetry: _loadUserData,
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _buildProfileHeader(),
                      const SizedBox(height: 24),
                      _buildProfileInfo(),
                      const SizedBox(height: 24),
                      _buildLanguageSection(),
                      const SizedBox(height: 24),
                      _buildMenuItems(),
                      const SizedBox(height: 24),
                      _buildLogoutButton(),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }

  Widget _buildProfileHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: _pickImage,
            child: Stack(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: AppColors.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: _profileImage != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(50),
                          child: Image.network(
                            _profileImage!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const Icon(
                                Icons.person,
                                size: 50,
                                color: AppColors.primaryColor,
                              );
                            },
                          ),
                        )
                      : const Icon(
                          Icons.person,
                          size: 50,
                          color: AppColors.primaryColor,
                        ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.primaryColor,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.camera_alt,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _userName ?? 'Loading...',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            _email ?? 'Loading...',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.secondaryTextColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildProfileInfo() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        children: [
          _buildInfoRow(
            icon: Icons.phone,
            label: 'Mobile Number',
            value: _mobileNumber ?? 'Loading...',
          ),
          const Divider(height: 24),
          _buildInfoRow(
            icon: Icons.email,
            label: 'Email',
            value: _email ?? 'Loading...',
          ),
          const Divider(height: 24),
          _buildInfoRow(
            icon: Icons.shopping_bag,
            label: 'Total Orders',
            value: '24',
          ),
        ],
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
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: AppColors.primaryColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryTextColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLanguageSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.language,
                  color: AppColors.primaryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Language',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(
            valueListenable: LocaleService.notifier,
            builder: (_, current, __) {
              return Column(
                children: LocaleService.supported.map((code) {
                  final selected = current == code;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: selected ? null : () => _onLanguageTap(code),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: selected
                                ? AppColors.primaryColor
                                : AppColors.secondaryTextColor,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              LocaleService.displayName(code),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: AppColors.textColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _onLanguageTap(String code) async {
    await LocaleService.set(code);
    if (!mounted) return;
    CoreUtils.showSnackBar(context, 'Language changed to ${LocaleService.displayName(code)}');
  }

  Widget _buildMenuItems() {
    final menuItems = [
      {'icon': Icons.edit, 'title': 'Edit Profile'},
      {'icon': Icons.shopping_bag_outlined, 'title': StringConstants.myOrders},
      {'icon': Icons.favorite_outline, 'title': StringConstants.wishlist},
      {'icon': Icons.location_on_outlined, 'title': StringConstants.myAddresses},
      {'icon': Icons.payment, 'title': 'Payment Methods'},
      {'icon': Icons.settings, 'title': 'Settings'},
      {'icon': Icons.help, 'title': 'Help & Support'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: menuItems.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = menuItems[index];
          return ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                item['icon'] as IconData,
                color: AppColors.primaryColor,
                size: 20,
              ),
            ),
            title: Text(
              item['title'] as String,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.textColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppColors.secondaryTextColor,
            ),
            onTap: () {
              final title = item['title'] as String;
              if (title == StringConstants.myOrders) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MyOrdersScreen(),
                  ),
                );
              } else if (title == StringConstants.myAddresses) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AddressBookScreen(),
                  ),
                );
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: _logout,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.errorColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.logout, size: 20),
            SizedBox(width: 8),
            Text(
              StringConstants.logout,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: AppShimmer(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surfaceColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: const [
                  ShimmerCircle(size: 100),
                  SizedBox(height: 16),
                  ShimmerBox(width: 160, height: 18),
                  SizedBox(height: 8),
                  ShimmerBox(width: 200, height: 14),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surfaceColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: List.generate(3, (i) {
                  return Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 18),
                    child: Row(
                      children: const [
                        ShimmerBox(width: 40, height: 40, radius: 8),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerBox(width: 100, height: 10),
                              SizedBox(height: 8),
                              ShimmerBox(width: 180, height: 14),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: List.generate(5, (i) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Row(
                      children: const [
                        ShimmerBox(width: 40, height: 40, radius: 8),
                        SizedBox(width: 16),
                        Expanded(
                          child: ShimmerBox(
                              width: double.infinity, height: 14),
                        ),
                        SizedBox(width: 12),
                        ShimmerBox(width: 16, height: 16, radius: 4),
                      ],
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 24),
            const ShimmerBox(
                width: double.infinity, height: 50, radius: 12),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
