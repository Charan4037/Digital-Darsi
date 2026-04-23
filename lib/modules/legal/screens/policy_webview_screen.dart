import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../utils/theme/app_colors.dart';

/// Renders a storefront CMS page (Terms, Privacy, etc.) inside the app.
/// Content is loaded live from the given URL, so copy edits made on the
/// storefront show up without an app release.
class PolicyWebViewScreen extends StatefulWidget {
  final String title;
  final String url;

  const PolicyWebViewScreen({
    Key? key,
    required this.title,
    required this.url,
  }) : super(key: key);

  static const String termsUrl =
      'https://store.digitaldarsi.in/conditions-of-use';
  static const String privacyUrl =
      'https://store.digitaldarsi.in/privacy-notice';

  @override
  State<PolicyWebViewScreen> createState() => _PolicyWebViewScreenState();
}

class _PolicyWebViewScreenState extends State<PolicyWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.backgroundColor)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _error = null;
            });
          },
          onPageFinished: (_) async {
            await _hideStorefrontChrome();
            if (!mounted) return;
            setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            // Only surface main-frame failures; ignore stray resource 404s.
            if (error.isForMainFrame != true) return;
            setState(() {
              _error = error.description;
              _loading = false;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  /// Injects CSS that hides the storefront header, nav, footer, and any
  /// floating cart/checkout buttons so only the policy content is shown.
  Future<void> _hideStorefrontChrome() async {
    const css = '''
      header, nav, footer,
      .header, .site-header, .main-header, .shop-header,
      .footer, .site-footer, .main-footer,
      .breadcrumb, .breadcrumbs,
      .mini-cart, .cart-drawer, .floating-cart,
      .newsletter, .newsletter-section,
      .back-to-top {
        display: none !important;
      }
      body, html {
        background: #FFFBF5 !important;
        margin: 0 !important;
        padding: 16px !important;
        font-size: 15px !important;
        line-height: 1.6 !important;
        color: #18181B !important;
      }
      h1, h2, h3 { color: #18181B !important; }
      a { color: #E85C4B !important; }
    ''';
    try {
      await _controller.runJavaScript('''
        (function() {
          var style = document.createElement('style');
          style.innerHTML = `$css`;
          document.head.appendChild(style);
        })();
      ''');
    } catch (_) {
      // Injection is best-effort — page still renders if JS is restricted.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundColor,
        foregroundColor: AppColors.textColor,
        elevation: 0,
        title: Text(
          widget.title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textColor,
          ),
        ),
      ),
      body: Stack(
        children: [
          if (_error == null) WebViewWidget(controller: _controller),
          if (_loading && _error == null)
            const Center(
              child: CircularProgressIndicator(
                valueColor:
                    AlwaysStoppedAnimation<Color>(AppColors.accentColor),
              ),
            ),
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 48, color: AppColors.errorColor),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load $_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        _controller.loadRequest(Uri.parse(widget.url));
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accentColor,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
