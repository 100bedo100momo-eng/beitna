/// القلب المقسّم في اللوجو والشفاء النبضي على شاشة البدء.
library;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';

/// قلب ممتد بخلفية متدرجة، مع حلقتين نبضيتين.
class HeartPulsePainter extends CustomPainter {
  const HeartPulsePainter({
    required this.progress,
    this.primary = AppColors.terracotta,
    this.secondary = AppColors.teal,
    this.ring = 0.0,
  });

  /// 0..1 — مدى امتداد القلب.
  final double progress;
  final Color primary;
  final Color secondary;
  final double ring;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 160.0;
    canvas.scale(scale);

    if (ring > 0 && ring < 1) {
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = primary.withOpacity((1 - ring) * 0.45);
      canvas.drawCircle(const Offset(80, 80), 34 + ring * 46, ringPaint);
    }

    final breath = 1 + (progress * 0.06);
    canvas.save();
    canvas.translate(80, 80);
    canvas.scale(breath, breath);
    canvas.translate(-80, -80);

    // النصف الأيسر بالتراكوتا، والنصف الأيمن بالأخضر المزرق.
    final left = Paint()..color = primary;
    final right = Paint()..color = secondary;
    final leftPath = Path()
      ..moveTo(80, 132)
      ..cubicTo(48, 116, 30, 100, 30, 78)
      ..cubicTo(30, 62, 42, 52, 56, 52)
      ..cubicTo(66, 52, 78, 58, 80, 70);
    final rightPath = Path()
      ..moveTo(80, 132)
      ..cubicTo(112, 116, 130, 100, 130, 78)
      ..cubicTo(130, 62, 118, 52, 104, 52)
      ..cubicTo(94, 52, 82, 58, 80, 70);

    final leftPaint = Paint()
      ..color = left
      ..style = PaintingStyle.fill;
    final rightPaint = Paint()
      ..color = right
      ..style = PaintingStyle.fill;
    canvas.drawPath(leftPath, leftPaint);
    canvas.drawPath(rightPath, rightPaint);

    // خط التقسيم
    canvas.drawLine(
      const Offset(80, 52),
      const Offset(80, 132),
      Paint()
        ..color = Colors.white.withOpacity(0.55)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HeartPulsePainter old) =>
      old.progress != progress || old.ring != ring;
}

/// قلب صغير يستخدمه زرّ «حفظ» بعد التحفظ.
class HeartBadge extends StatelessWidget {
  const HeartBadge({super.key, required this.color, this.size = 22});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SmallHeartPainter(color),
      ),
    );
  }
}

class _SmallHeartPainter extends CustomPainter {
  _SmallHeartPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.scale(scale);
    canvas.drawPath(
      Path()
        ..moveTo(12, 21)
        ..cubicTo(4, 16, 2, 12.5, 2, 9)
        ..cubicTo(2, 6, 4.5, 4.5, 7.5, 4.5)
        ..cubicTo(9.5, 4.5, 11, 5.6, 12, 7.2)
        ..cubicTo(13, 5.6, 14.5, 4.5, 16.5, 4.5)
        ..cubicTo(19.5, 4.5, 22, 6, 22, 9)
        ..cubicTo(22, 12.5, 20, 16, 12, 21)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SmallHeartPainter old) => old.color != color;
}
