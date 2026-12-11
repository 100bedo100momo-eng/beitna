/// برطمان الخزينة: المستوى ينعكس على الرصيد، والعملات تترتّب، واللون
/// يحمّر قرب النفاد (دون أن يغيّر شكل البرطان).
library;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// عملة متحركة داخلة في البرطان (تُستخدم في رسوم الحفظ).
class CoinFly {
  const CoinFly({
    required this.progress,
    required this.angle,
    required this.offset,
    this.visible = true,
  });

  /// 0 = خارج البرطان، 1 = داخله.
  final double progress;
  final double angle;
  final Offset offset;
  final bool visible;
}

class JarPainter extends CustomPainter {
  const JarPainter({
    required this.fillRatio,
    this.coinColor = AppColors.honey,
    this.jarColor = AppColors.terracotta,
    this.liquidColor,
    this.coins = const [],
    this.pulse = 0.0,
    this.low = false,
    this.glassHighlight = true,
  });

  /// 0..1 — نسبة الرصيد إلى هدف عرضي (يحدده الراوي).
  final double fillRatio;
  final Color coinColor;
  final Color jarColor;
  final Color? liquidColor;
  final List<CoinFly> coins;
  final double pulse;
  final bool low;
  final bool glassHighlight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final jarRect = Rect.fromLTWH(w * 0.12, h * 0.18, w * 0.76, h * 0.72);
    final neckRect = Rect.fromLTWH(w * 0.34, h * 0.1, w * 0.32, h * 0.08);
    final liquidTop = jarRect.top + jarRect.height * (1 - fillRatio.clamp(0.0, 1.0));

    final outline = Paint()
      ..color = jarColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // قشرة البرطان
    final body = Path()
      ..moveTo(jarRect.left, jarRect.top)
      ..lineTo(jarRect.left, jarRect.bottom - 18)
      ..quadraticBezierTo(jarRect.left, jarRect.bottom, jarRect.left + 18, jarRect.bottom)
      ..lineTo(jarRect.right - 18, jarRect.bottom)
      ..quadraticBezierTo(jarRect.right, jarRect.bottom, jarRect.right, jarRect.bottom - 18)
      ..lineTo(jarRect.right, jarRect.top);
    canvas.drawPath(body, outline);
    canvas.drawRect(neckRect, outline);

    // الزجاج
    final glass = Paint()
      ..color = jarColor.withOpacity(0.07)
      ..style = PaintingStyle.fill;
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(jarRect, glass);
    if (fillRatio > 0.01) {
      final liquid = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (liquidColor ?? AppColors.teal).withOpacity(0.55),
            (liquidColor ?? AppColors.teal).withOpacity(0.9),
          ],
        ).createShader(Rect.fromLTWH(jarRect.left, liquidTop, jarRect.width, jarRect.height));
      final wave = Path()
        ..moveTo(jarRect.left, liquidTop)
        ..cubicTo(
          jarRect.left + jarRect.width * 0.25,
          liquidTop - 9 * (0.6 + pulse * 0.4),
          jarRect.left + jarRect.width * 0.55,
          liquidTop + 9 * (0.6 + pulse * 0.4),
          jarRect.right,
          liquidTop,
        )
        ..lineTo(jarRect.right, jarRect.bottom)
        ..lineTo(jarRect.left, jarRect.bottom)
        ..close();
      canvas.drawPath(wave, liquid);
    }
    canvas.restore();

    // عملات داخل البرطان
    for (final coin in coins) {
      if (!coin.visible) continue;
      final center = Offset(
        jarRect.center.dx + coin.offset.dx,
        jarRect.bottom - 12 - (1 - coin.progress) * jarRect.height * 0.9,
      );
      final radius = 7 * (0.6 + coin.progress * 0.4);
      final coinPaint = Paint()
        ..color = coinColor.withOpacity(0.9)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, radius, coinPaint);
      canvas.drawCircle(
        center,
        radius * 0.55,
        Paint()
          ..color = jarColor.withOpacity(0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // هالء زجاجي
    if (glassHighlight) {
      final highlight = Paint()
        ..color = Colors.white.withOpacity(0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(jarRect.left + jarRect.width * 0.18, jarRect.top + 26),
        Offset(jarRect.left + jarRect.width * 0.18, jarRect.bottom - 34),
        highlight,
      );
    }

    // القيمة الكبيرة
    final label = TextPainter(
      text: TextSpan(
        text: '${(fillRatio.clamp(0.0, 1.0) * 100).round()}%',
        style: TextStyle(
          color: low ? AppColors.tomato : AppColors.ink,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          fontFamily: AppText.numberFamily,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: jarRect.width * 0.8);
    label.paint(
      canvas,
      Offset(
        jarRect.center.dx - label.width / 2,
        jarRect.top + jarRect.height * 0.34,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant JarPainter oldDelegate) =>
      oldDelegate.fillRatio != fillRatio ||
      oldDelegate.coins != coins ||
      oldDelegate.pulse != pulse ||
      oldDelegate.low != low ||
      oldDelegate.liquidColor != liquidColor;
}
