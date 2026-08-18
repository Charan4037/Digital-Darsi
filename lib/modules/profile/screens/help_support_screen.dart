import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kMuted, kPillBg;

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _phone = '8341933684';
  static const _email = 'myvillage.523247@gmail.com';
  static const _address = 'Near west ele.school, Kurched road, Darsi – 523247';

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _call() => _launch('tel:$_phone');
  void _whatsapp() => _launch('https://wa.me/91$_phone?text=HELP');
  void _sendEmail() => _launch('mailto:$_email');
  void _facebook() =>
      _launch('https://www.facebook.com/profile.php?id=61591974317358');
  void _youtube() =>
      _launch('https://www.youtube.com/@DarsiOnlineStore');
  void _instagram() => _launch('https://www.instagram.com/darsionlinestore/');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: kPageBg,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Help & Support',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: kInk,
          ),
        ),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          // Hero banner
          Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF10B981), Color(0xFF059669)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.support_agent_rounded,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'We\'re here to help!',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Reach us through any of the channels below.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Contact Us
          _sectionLabel('Contact Us'),
          _contactCard(children: [
            _contactRow(
              iconWidget: const Icon(Icons.phone_rounded, color: Color(0xFF10B981), size: 20),
              iconColor: const Color(0xFF10B981),
              title: 'Call Us',
              subtitle: _phone,
              onTap: _call,
            ),
            _divider(),
            _contactRow(
              iconWidget: const Icon(Icons.chat_rounded, color: Color(0xFF25D366), size: 20),
              iconColor: const Color(0xFF25D366),
              title: 'WhatsApp',
              subtitle: 'Send "HELP" to $_phone',
              onTap: _whatsapp,
            ),
            _divider(),
            _contactRow(
              iconWidget: const Icon(Icons.email_rounded, color: Color(0xFFEA4335), size: 20),
              iconColor: const Color(0xFFEA4335),
              title: 'Email Us',
              subtitle: _email,
              onTap: _sendEmail,
            ),
          ]),

          const SizedBox(height: 20),

          // Location
          _sectionLabel('Our Location'),
          _contactCard(children: [
            _contactRow(
              iconWidget: const Icon(Icons.location_on_rounded, color: Color(0xFFFF6B35), size: 20),
              iconColor: const Color(0xFFFF6B35),
              title: 'Store Address',
              subtitle: _address,
              onTap: null,
            ),
          ]),

          const SizedBox(height: 20),

          // Social Media
          _sectionLabel('Follow Us'),
          _contactCard(children: [
            _contactRow(
              iconWidget: const Icon(Icons.facebook_rounded, color: Color(0xFF1877F2), size: 20),
              iconColor: const Color(0xFF1877F2),
              title: 'Facebook',
              subtitle: 'Darsi Online Store',
              onTap: _facebook,
            ),
            _divider(),
            _contactRow(
              iconWidget: const FaIcon(FontAwesomeIcons.youtube, color: Color(0xFFFF0000), size: 20),
              iconColor: const Color(0xFFFF0000),
              title: 'YouTube',
              subtitle: 'Darsi Online Store',
              onTap: _youtube,
            ),
            _divider(),
            _contactRow(
              iconWidget: const FaIcon(FontAwesomeIcons.instagram, color: Color(0xFFE4405F), size: 20),
              iconColor: const Color(0xFFE4405F),
              title: 'Instagram',
              subtitle: '@darsionlinestore',
              onTap: _instagram,
            ),
          ]),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: kMuted,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _contactCard({required List<Widget> children}) {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _divider() => const Divider(height: 1, color: kCardBorder, indent: 64);

  Widget _contactRow({
    required Widget iconWidget,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: iconWidget,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: kInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: kMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: kPillBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 12,
                  color: kMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
