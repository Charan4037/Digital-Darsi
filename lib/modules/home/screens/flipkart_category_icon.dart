import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

class FlipkartCategoryIcon extends StatelessWidget {
  final String categoryName;
  final bool isSelected;
  final String? imageUrl;
  final Color outlineColor;

  const FlipkartCategoryIcon({
    Key? key,
    required this.categoryName,
    required this.isSelected,
    this.imageUrl,
    this.outlineColor = Colors.white,
  }) : super(key: key);

  String _getIconType(String name) {
    final upper = name.toUpperCase();
    if (upper == 'ALL' || upper == 'మొత్తం' || upper == 'అన్నీ') return 'ALL';
    if (upper.contains('STAPLES') || upper.contains('సటపలస')) return 'STAPLES';
    if (upper.contains('SNACKS') ||
        upper.contains('సనకస') ||
        upper.contains('BEVERAGES') ||
        upper.contains('పానీయాలు')) return 'SNACKS';
    if (upper.contains('PACKAGED') || upper.contains('ప్యాకేజడ్')) {
      return 'PACKAGED';
    }
    if (upper.contains('DAIRY') ||
        upper.contains('పాలు') ||
        upper.contains('EGG') ||
        upper.contains('గుడ్డు')) return 'DAIRY';
    if (upper.contains('BUILDING') ||
        upper.contains('MATERIALS') ||
        upper.contains('నిర్మాణ')) return 'BUILDING';
    if (upper.contains('PIPES') ||
        upper.contains('FITTINGS') ||
        upper.contains('పైపులు')) return 'PIPES';
    if (upper.contains('LIGHTING') ||
        upper.contains('లైటింగ్') ||
        upper.contains('దీపాలు')) return 'LIGHTING';
    if (upper.contains('STATIONERY') ||
        upper.contains('స్టేషనరీ') ||
        upper.contains('నోట్‌బుక్') ||
        upper.contains('పుస్తకాలు')) return 'STATIONERY';
    if (upper.contains('HANDYMAN') ||
        upper.contains('ప్లంబింగ్') ||
        upper.contains('PLUMBING') ||
        upper.contains('PAINTING')) return 'HANDYMAN';
    if (upper.contains('ELECTRICAL') || upper.contains('ఎలక్ట్రికల్')) {
      return 'ELECTRICAL';
    }
    return '';
  }

  Widget _buildCanvasIcon(String type) => SizedBox(
        width: 32,
        height: 32,
        child: CustomPaint(
          painter: _FlipkartCategoryIconPainter(
            type: type,
            outlineColor: outlineColor,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Prefer the actual image from the API when available.
    // Canvas icons are used only when no image URL is provided or fails to load.
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      final type = _getIconType(categoryName);
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: CachedNetworkImage(
          imageUrl: imageUrl!,
          width: 32,
          height: 32,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            color: Colors.white.withOpacity(0.15),
            width: 32,
            height: 32,
          ),
          errorWidget: (_, __, ___) => type.isNotEmpty
              ? _buildCanvasIcon(type)
              : Icon(Icons.category_rounded, color: outlineColor, size: 20),
        ),
      );
    }

    final type = _getIconType(categoryName);
    if (type.isNotEmpty) return _buildCanvasIcon(type);

    return Icon(
      Icons.category_rounded,
      color: outlineColor,
      size: 20,
    );
  }
}

class _FlipkartCategoryIconPainter extends CustomPainter {
  final String type;
  final Color outlineColor;

  _FlipkartCategoryIconPainter({
    required this.type,
    required this.outlineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Scale canvas so drawings defined in 32x32 viewbox scale correctly
    canvas.save();
    canvas.scale(size.width / 32.0, size.height / 32.0);

    final paint = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final fillPaint = Paint()
      ..color = const Color(0xFFFFD200) // Flipkart-yellow accent
      ..style = PaintingStyle.fill;

    switch (type) {
      case 'ALL':
        // Box 1 (Top Left)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 2, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        // Box 2 (Top Right)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(18, 2, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        // Box 3 (Bottom Left)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 18, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        // Box 4 (Bottom Right - Filled and outlined)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(18, 18, 10, 10),
            const Radius.circular(2),
          ),
          fillPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(18, 18, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        break;

      case 'STAPLES':
        // Grain sack lower filled
        final fillPath = Path()
          ..moveTo(10, 14)
          ..lineTo(22, 14)
          ..lineTo(20, 26)
          ..lineTo(12, 26)
          ..close();
        canvas.drawPath(fillPath, fillPaint);

        // Sack outline
        final outlinePath = Path()
          ..moveTo(11, 6)
          ..lineTo(21, 6)
          ..quadraticBezierTo(25, 8, 23, 14)
          ..lineTo(21, 28)
          ..lineTo(11, 28)
          ..lineTo(9, 14)
          ..quadraticBezierTo(7, 8, 11, 6);
        canvas.drawPath(outlinePath, paint);

        // Sack string line
        canvas.drawLine(const Offset(11, 10), const Offset(21, 10), paint);
        break;

      case 'SNACKS':
        // Cup straw
        canvas.drawLine(const Offset(16, 2), const Offset(22, 10), paint);

        // Cup band filled
        canvas.drawRect(const Rect.fromLTWH(9, 16, 14, 8), fillPaint);

        // Cup outline
        final cupPath = Path()
          ..moveTo(8, 10)
          ..lineTo(24, 10)
          ..lineTo(21, 28)
          ..lineTo(11, 28)
          ..close();
        canvas.drawPath(cupPath, paint);

        // Cup rim
        canvas.drawLine(const Offset(7, 10), const Offset(25, 10), paint);
        break;

      case 'PACKAGED':
        // Yellow middle band
        canvas.drawRect(const Rect.fromLTWH(4, 16, 24, 8), fillPaint);

        // Box outline
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 6, 24, 20),
            const Radius.circular(4),
          ),
          paint,
        );

        // Horizontal fold line
        canvas.drawLine(const Offset(4, 12), const Offset(28, 12), paint);
        break;

      case 'DAIRY':
        // Yellow cap
        canvas.drawRect(const Rect.fromLTWH(12, 4, 8, 4), fillPaint);
        canvas.drawRect(const Rect.fromLTWH(12, 4, 8, 4), paint);

        // Liquid filled
        final liquidPath = Path()
          ..moveTo(10, 18)
          ..quadraticBezierTo(14, 17, 17, 19)
          ..quadraticBezierTo(21, 20, 22, 18)
          ..lineTo(22, 26)
          ..lineTo(10, 26)
          ..close();
        canvas.drawPath(liquidPath, fillPaint);

        // Bottle outline
        final bottlePath = Path()
          ..moveTo(11, 8)
          ..lineTo(21, 8)
          ..lineTo(21, 12)
          ..lineTo(24, 16)
          ..lineTo(24, 28)
          ..lineTo(8, 28)
          ..lineTo(8, 16)
          ..lineTo(11, 12)
          ..close();
        canvas.drawPath(bottlePath, paint);
        break;

      case 'BUILDING':
        // Brick 1 (Bottom Left - filled and outlined)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 16, 16, 10),
            const Radius.circular(2),
          ),
          fillPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 16, 16, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        // Brick 2 (Top Right - outline only)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(12, 4, 16, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        break;

      case 'PIPES':
        // CPVC connector block (filled and outlined)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(12, 12, 10, 10),
            const Radius.circular(2),
          ),
          fillPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(12, 12, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );

        // Left pipe tube (thicker stroke)
        final thickPaint = Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0;
        canvas.drawLine(const Offset(2, 17), const Offset(12, 17), thickPaint);
        // Bottom pipe tube
        canvas.drawLine(const Offset(17, 22), const Offset(17, 30), thickPaint);
        break;

      case 'LIGHTING':
        // Lamp shade filled and outlined
        final shadePath = Path()
          ..moveTo(11, 6)
          ..lineTo(21, 6)
          ..lineTo(25, 16)
          ..lineTo(7, 16)
          ..close();
        canvas.drawPath(shadePath, fillPaint);
        canvas.drawPath(shadePath, paint);

        // Stem
        canvas.drawLine(const Offset(16, 16), const Offset(16, 26), paint);

        // Thick Base
        final thickPaint = Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0;
        canvas.drawLine(const Offset(11, 26), const Offset(21, 26), thickPaint);
        break;

      case 'STATIONERY':
        // Book outline
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 6, 18, 22),
            const Radius.circular(2),
          ),
          paint,
        );
        // Book page lines
        canvas.drawLine(const Offset(8, 12), const Offset(18, 12), paint);
        canvas.drawLine(const Offset(8, 18), const Offset(18, 18), paint);

        // Pencil tip/eraser circle
        canvas.drawCircle(const Offset(24, 8), 3.0, fillPaint);
        canvas.drawCircle(const Offset(24, 8), 3.0, paint);

        // Pencil stem
        final thickPaint = Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0;
        canvas.drawLine(const Offset(24, 8), const Offset(18, 22), thickPaint);
        break;

      case 'HANDYMAN':
        // Tool handle (thick fill and outlined)
        final thickFill = Paint()
          ..color = const Color(0xFFFFD200)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0;
        canvas.drawLine(const Offset(10, 22), const Offset(22, 10), thickFill);
        canvas.drawLine(const Offset(10, 22), const Offset(22, 10), paint);

        // Hammer/wrench head
        canvas.drawCircle(const Offset(24, 8), 6.0, paint);
        // Handle bottom tip
        canvas.drawCircle(const Offset(8, 24), 4.0, paint);
        break;

      case 'ELECTRICAL':
        // Plug box
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10, 12, 12, 12),
            const Radius.circular(2),
          ),
          fillPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10, 12, 12, 12),
            const Radius.circular(2),
          ),
          paint,
        );

        // Prongs
        canvas.drawLine(const Offset(13, 12), const Offset(13, 4), paint);
        canvas.drawLine(const Offset(19, 12), const Offset(19, 4), paint);

        // Wire cord
        final wirePath = Path()
          ..moveTo(16, 24)
          ..quadraticBezierTo(16, 28, 20, 30);
        canvas.drawPath(wirePath, paint);
        break;

      default:
        // Generic shopping bag fallback
        canvas.drawCircle(const Offset(16, 14), 6.0, fillPaint);
        final bagPath = Path()
          ..moveTo(8, 14)
          ..lineTo(24, 14)
          ..lineTo(26, 28)
          ..lineTo(6, 28)
          ..close();
        canvas.drawPath(bagPath, paint);
        final handlePath = Path()
          ..moveTo(11, 14)
          ..quadraticBezierTo(16, 6, 21, 14);
        canvas.drawPath(handlePath, paint);
        break;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FlipkartCategoryIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.outlineColor != outlineColor;
}
