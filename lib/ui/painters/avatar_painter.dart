/// شخصيتان مجرّدتان بخط عريض بلون كل طرف — تُستخدمان في البطاقات
/// المشتركة وفي شاشة «من جيبي».
library;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

class AvatarPainter extends CustomPainter {
  const AvatarPainter({
    required this.leftColor,
    required this.rightColor,
    this.leftHair = false,
    this.rightHair = false,
    this.overlap = 0.28,
  });

  final Color leftColor;
  final Color rightColor;
  final bool leftHair;
  final bool rightHair;

  /// نسبة تداخل الشكلين (0..0.6).
  final double overlap;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 120.0;
    canvas.scale(scale);
    final left = Paint()..color = leftColor;
    final right = Paint()..color = rightColor;

    // كتفَي الجهة اليمنى
    canvas.drawCircle(const Offset(88, 52), 26, right);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(62, 62, 52, 48),
        const Radius.circular(24),
      ),
      right,
    );

    // كتفَي الجهة اليسرى (يغطي جزئيًا الأيمن)
    canvas.drawCircle(const Offset(32, 52), 26, left);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4, 62, 52, 48),
        const Radius.circular(24),
      ),
      left,
    );

    // تفاصيل الشعر
    if (leftHair) {
      final hair = Paint()..color = AppColors.ink.withOpacity(0.85);
      canvas.drawArc(Rect.fromCircle(center: const Offset(32, 52), radius: 26), 3.14, 3.14, false, hair);
    }
    if (rightHair) {
      final hair = Paint()..color = AppColors.ink.withOpacity(0.85);
      canvas.drawArc(Rect.fromCircle(center: const Offset(88, 52), radius: 26), 3.14, 3.14, false, hair);
    }
  }

  @override
  bool shouldRepaint(covariant AvatarPainter oldDelegate) =>
      oldDelegate.leftColor != leftColor ||
      oldDelegate.rightColor != rightColor ||
      oldDelegate.leftHair != leftHair ||
      oldDelegate.rightHair != rightHair ||
      oldDelegate.overlap != overlap;
}

/// بطاقة شخصية: صورة مجرّدة + اسم + دور.
class PartnerAvatar extends StatelessWidget {
  const PartnerAvatar({
    super.key,
    required this.name,
    required this.color,
    this.role,
    this.size = 64,
    this.hair = false,
    this.borderColor,
  });

  final String name;
  final Color color;
  final String? role;
  final double size;
  final bool hair;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipOval(
              child: CustomPaint(
                painter: AvatarPainter(
                  leftColor: color,
                  rightColor: color.withOpacity(0.55),
                  leftHair: hair,
                  rightHair: hair,
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: AppText.body(
                  size: 10,
                  color: Colors.white,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
