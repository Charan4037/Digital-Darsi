import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../utils/theme/app_colors.dart';

/// Dismissible "update available" prompt shown when the installed version
/// is behind the latest but still at/above the admin's minimum. Either
/// button proceeds into the app afterward — "Update Now" additionally opens
/// the store listing first.
Future<void> showOptionalUpdateDialog(
  BuildContext context, {
  required String storeUrl,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Update Available', style: TextStyle(fontWeight: FontWeight.w700)),
      content: Text(message, style: const TextStyle(height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Later'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.gradientEnd),
          onPressed: () async {
            final uri = Uri.tryParse(storeUrl);
            if (uri != null && await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          },
          child: const Text('Update Now'),
        ),
      ],
    ),
  );
}
