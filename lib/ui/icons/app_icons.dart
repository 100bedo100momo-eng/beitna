/// أيقونات مرسومة بخط واحد سميك بزوايا مدورة — بلا مكتبات أيقونات جاهزة.
///
/// الدقة: كل شكل يُرسم بمسار يدوي على [Canvas] بحجم يساوي أصغر ضلع، فتبقى
/// الحواف ناعمة عند أي حجم (من 16px في قائمة إلى 40px في البطاقات).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';

/// أنواع الأيقونات المستخدمة في الواجهة والفئات.
enum GlyphKind {
  wallet,
  jar,
  plus,
  home,
  receipt,
  bill,
  chart,
  scale,
  bell,
  settings,
  lock,
  backup,
  logout,
  copy,
  share,
  search,
  close,
  chevronDown,
  chevronUp,
  chevronLeft,
  chevronRight,
  filter,
  camera,
  check,
  alert,
  sparkle,
  calendar,
  download,
  upload,
  user,
  heart,
  gift,
  bolt,
  droplet,
  flame,
  wifi,
  phone,
  cart,
  leaf,
  bus,
  fuel,
  cross,
  book,
  shirt,
  play,
  wrench,
  baby,
  cup,
  paw,
  pill,
  car,
  tools,
  target,
  pawPrint,
  mapPin,
  trash,
}

class AppIcon extends StatelessWidget {
  const AppIcon({
    super.key,
    required this.kind,
    this.size = 22,
    this.color,
    this.strokeWidth = 2.2,
  });

  final GlyphKind kind;
  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GlyphPainter(kind: kind, color: resolved, strokeWidth: strokeWidth),
      ),
    );
  }
}

/// أيقونة فئة حسب مفتاح النص (`electric`، `water` …).
class CategoryGlyph extends StatelessWidget {
  const CategoryGlyph({
    super.key,
    required this.iconKey,
    this.size = 24,
    this.color,
  });

  final String iconKey;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? Theme.of(context).colorScheme.primary;
    return AppIcon(
      kind: glyphForKey(iconKey),
      size: size,
      color: resolved,
    );
  }
}

/// يحوّل مفتاح فئة مستخدَم في البيانات إلى شكل مرسوم.
GlyphKind glyphForKey(String key) {
    switch (key) {
      case 'electric':
      case 'electricity':
        return GlyphKind.bolt;
      case 'water':
        return GlyphKind.droplet;
      case 'gas':
        return GlyphKind.flame;
      case 'internet':
      case 'net':
        return GlyphKind.wifi;
      case 'mobile':
      case 'phone':
        return GlyphKind.phone;
      case 'rent':
      case 'housing':
        return GlyphKind.home;
      case 'groceries':
      case 'market':
        return GlyphKind.cart;
      case 'vegetables':
      case 'fruit':
        return GlyphKind.leaf;
      case 'transport':
      case 'metro':
        return GlyphKind.bus;
      case 'fuel':
      case 'petrol':
        return GlyphKind.fuel;
      case 'health':
      case 'medicine':
        return GlyphKind.cross;
      case 'school':
      case 'tuition':
        return GlyphKind.book;
      case 'clothes':
        return GlyphKind.shirt;
      case 'gifts':
        return GlyphKind.gift;
      case 'entertainment':
      case 'fun':
        return GlyphKind.play;
      case 'repairs':
      case 'maintenance':
        return GlyphKind.wrench;
      case 'children':
      case 'kids':
        return GlyphKind.baby;
      case 'coffee':
        return GlyphKind.cup;
      case 'pets':
        return GlyphKind.paw;
      case 'pharmacy':
        return GlyphKind.pill;
      case 'taxi':
        return GlyphKind.car;
      case 'construction':
        return GlyphKind.tools;
      case 'salary':
      case 'paycheck':
        return GlyphKind.wallet;
      case 'bonus':
      case 'award':
        return GlyphKind.sparkle;
      case 'goal':
      case 'savings':
        return GlyphKind.target;
      case 'other':
        return GlyphKind.receipt;
    default:
      return GlyphKind.receipt;
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({
    required this.kind,
    required this.color,
    required this.strokeWidth,
  });

  final GlyphKind kind;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    final rect = Rect.fromLTWH(0, 0, 24, 24);

    switch (kind) {
      case GlyphKind.wallet:
        _roundedRect(canvas, const Rect.fromLTWH(3, 6, 18, 12), 3, paint);
        canvas.drawLine(const Offset(3, 12), const Offset(21, 12), paint);
        canvas.drawCircle(const Offset(19.5, 12), 1.1, paint);
      case GlyphKind.jar:
        _roundedRect(canvas, const Rect.fromLTWH(5, 8, 14, 13), 3, paint);
        canvas.drawLine(const Offset(7, 8), const Offset(17, 8), paint);
        canvas.drawLine(const Offset(12, 4.5), const Offset(12, 8), paint);
        canvas.drawCircle(const Offset(12, 5.2), 1.2, paint);
        canvas.drawLine(const Offset(8, 15), const Offset(16, 15), paint);
      case GlyphKind.plus:
        canvas.drawLine(const Offset(12, 5), const Offset(12, 19), paint);
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), paint);
      case GlyphKind.home:
        canvas.drawPath(
          Path()
            ..moveTo(4, 11)
            ..lineTo(12, 4)
            ..lineTo(20, 11)
            ..lineTo(19, 20)
            ..lineTo(5, 20)
            ..close(),
          paint,
        );
        _roundedRect(canvas, const Rect.fromLTWH(10, 12.5, 4, 7.5), 1, paint);
      case GlyphKind.receipt:
        _roundedRect(canvas, const Rect.fromLTWH(6, 3, 12, 18), 1.5, paint);
        canvas.drawLine(const Offset(9, 8), const Offset(15, 8), paint);
        canvas.drawLine(const Offset(9, 11.5), const Offset(15, 11.5), paint);
        canvas.drawLine(const Offset(9, 15), const Offset(13, 15), paint);
      case GlyphKind.bill:
        _roundedRect(canvas, const Rect.fromLTWH(4, 4, 16, 16), 2, paint);
        canvas.drawCircle(const Offset(16, 8), 1.4, paint);
        canvas.drawLine(const Offset(8, 13), const Offset(16, 13), paint);
        canvas.drawLine(const Offset(8, 17), const Offset(13, 17), paint);
      case GlyphKind.chart:
        canvas.drawLine(const Offset(4, 20), const Offset(20, 20), paint);
        _roundedRect(canvas, const Rect.fromLTWH(6, 12, 3.4, 8), 1, fill);
        _roundedRect(canvas, const Rect.fromLTWH(10.3, 7, 3.4, 13), 1, fill);
        _roundedRect(canvas, const Rect.fromLTWH(14.6, 9, 3.4, 11), 1, fill);
      case GlyphKind.scale:
        canvas.drawLine(const Offset(12, 3), const Offset(12, 19), paint);
        canvas.drawLine(const Offset(5, 19), const Offset(19, 19), paint);
        canvas.drawLine(const Offset(4, 9), const Offset(10, 9), paint);
        canvas.drawLine(const Offset(14, 9), const Offset(20, 9), paint);
        canvas.drawLine(const Offset(4, 9), const Offset(6.5, 3), paint);
        canvas.drawLine(const Offset(20, 9), const Offset(17.5, 3), paint);
        canvas.drawArc(Rect.fromCenter(center: const Offset(7, 12), width: 6, height: 5.5), 0.1, 3.0, false, paint);
        canvas.drawArc(Rect.fromCenter(center: const Offset(17, 12), width: 6, height: 5.5), 0.1, 3.0, false, paint);
      case GlyphKind.bell:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..cubicTo(9.5, 3, 8, 5.5, 8, 8.5)
            ..lineTo(8, 11)
            ..cubicTo(8, 13.5, 9.5, 15, 12, 15)
            ..cubicTo(14.5, 15, 16, 13.5, 16, 11)
            ..lineTo(16, 8.5)
            ..cubicTo(16, 5.5, 14.5, 3, 12, 3)
            ..close(),
          paint,
        );
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(12, 17), width: 12, height: 3.4),
          0.0,
          3.14,
          false,
          paint,
        );
      case GlyphKind.settings:
        canvas.drawCircle(const Offset(12, 12), 7.2, paint);
        for (final angle in [0.0, 1.047, 2.094, 3.141, 4.188, 5.236]) {
          final dx = 12 + 9.2 * _cos(angle);
          final dy = 12 + 9.2 * _sin(angle);
          canvas.drawCircle(Offset(dx, dy), 1.15, paint);
        }
      case GlyphKind.lock:
        canvas.drawArc(Rect.fromCircle(center: const Offset(12, 9.5), radius: 4), 3.14, 3.14, false, paint);
        _roundedRect(canvas, const Rect.fromLTWH(7, 9.5, 10, 10), 2.2, paint);
        canvas.drawLine(const Offset(12, 13), const Offset(12, 16.5), paint);
        canvas.drawCircle(const Offset(12, 15), 0.9, fill);
      case GlyphKind.backup:
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 7.5),
          3.4,
          3.4,
          false,
          paint,
        );
        final tip = Path()
          ..moveTo(12.5, 4.5)
          ..lineTo(16.5, 8.5)
          ..lineTo(9.5, 12.5);
        canvas.drawPath(tip, paint);
      case GlyphKind.logout:
        canvas.drawLine(const Offset(4, 5), const Offset(15, 5), paint);
        canvas.drawPath(
          Path()
            ..moveTo(16, 5)
            ..lineTo(20, 5)
            ..lineTo(20, 9)
            ..lineTo(16, 9),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9, 20)
            ..lineTo(9, 4)
            ..lineTo(15, 4)
            ..lineTo(15, 16),
          paint,
        );
        canvas.drawLine(const Offset(15, 9), const Offset(20, 14), paint);
      case GlyphKind.copy:
        _roundedRect(canvas, const Rect.fromLTWH(8, 8, 12, 12), 2, paint);
        _roundedRect(canvas, const Rect.fromLTWH(4, 4, 12, 12), 2, paint);
      case GlyphKind.share:
        canvas.drawCircle(const Offset(12, 12), 6.5, paint);
        for (final point in [
          const Offset(5, 5),
          const Offset(19, 5),
          const Offset(12, 19),
        ]) {
          canvas.drawCircle(point, 2.6, paint);
        }
      case GlyphKind.search:
        canvas.drawCircle(const Offset(11, 11), 6.2, paint);
        canvas.drawLine(const Offset(15.5, 15.5), const Offset(20, 20), paint);
      case GlyphKind.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), paint);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), paint);
      case GlyphKind.chevronDown:
        canvas.drawLine(const Offset(6, 9), const Offset(12, 15), paint);
        canvas.drawLine(const Offset(12, 15), const Offset(18, 9), paint);
      case GlyphKind.chevronUp:
        canvas.drawLine(const Offset(6, 15), const Offset(12, 9), paint);
        canvas.drawLine(const Offset(12, 9), const Offset(18, 15), paint);
      case GlyphKind.chevronLeft:
        canvas.drawLine(const Offset(15, 6), const Offset(9, 12), paint);
        canvas.drawLine(const Offset(9, 12), const Offset(15, 18), paint);
      case GlyphKind.chevronRight:
        canvas.drawLine(const Offset(9, 6), const Offset(15, 12), paint);
        canvas.drawLine(const Offset(15, 12), const Offset(9, 18), paint);
      case GlyphKind.filter:
        canvas.drawPath(
          Path()
            ..moveTo(5, 4)
            ..lineTo(19, 4)
            ..lineTo(16.5, 12)
            ..lineTo(13.5, 12)
            ..lineTo(11, 19)
            ..lineTo(13, 19)
            ..lineTo(16, 12)
            ..lineTo(17.5, 12)
            ..close(),
          paint,
        );
      case GlyphKind.camera:
        _roundedRect(canvas, const Rect.fromLTWH(3, 7, 18, 13), 2, paint);
        canvas.drawLine(const Offset(9, 7), const Offset(11, 3), paint);
        canvas.drawLine(const Offset(15, 7), const Offset(13, 3), paint);
        canvas.drawCircle(const Offset(12, 13.5), 3.4, paint);
      case GlyphKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(5, 12.5)
            ..lineTo(10, 17.5)
            ..lineTo(19, 7),
          paint,
        );
      case GlyphKind.alert:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..lineTo(21, 20)
            ..lineTo(3, 20)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(12, 9), const Offset(12, 14), paint);
        canvas.drawCircle(const Offset(12, 17.5), 1.1, fill);
      case GlyphKind.sparkle:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..quadraticBezierTo(13.2, 8.8, 18, 12)
            ..quadraticBezierTo(13.2, 15.2, 12, 21)
            ..quadraticBezierTo(10.8, 15.2, 6, 12)
            ..quadraticBezierTo(10.8, 8.8, 12, 3)
            ..close(),
          paint,
        );
      case GlyphKind.calendar:
        _roundedRect(canvas, const Rect.fromLTWH(4, 5, 16, 15), 2, paint);
        canvas.drawLine(const Offset(4, 9), const Offset(20, 9), paint);
        canvas.drawLine(const Offset(8, 3), const Offset(8, 7), paint);
        canvas.drawLine(const Offset(16, 3), const Offset(16, 7), paint);
        for (final dx in <double>[7.5, 12, 16.5]) {
          canvas.drawCircle(Offset(dx, 13.5), 1.1, fill);
        }
      case GlyphKind.download:
        canvas.drawLine(const Offset(12, 4), const Offset(12, 15), paint);
        canvas.drawLine(const Offset(8, 12), const Offset(12, 16), paint);
        canvas.drawLine(const Offset(16, 12), const Offset(12, 16), paint);
        canvas.drawLine(const Offset(5, 19), const Offset(19, 19), paint);
      case GlyphKind.upload:
        canvas.drawLine(const Offset(12, 19), const Offset(12, 9), paint);
        canvas.drawLine(const Offset(8, 15), const Offset(12, 11), paint);
        canvas.drawLine(const Offset(16, 15), const Offset(12, 11), paint);
        canvas.drawLine(const Offset(5, 5), const Offset(19, 5), paint);
      case GlyphKind.user:
        canvas.drawCircle(const Offset(12, 8.5), 4.6, paint);
        canvas.drawArc(Rect.fromCircle(center: const Offset(12, 20), radius: 7), 3.14, 3.14, false, paint);
      case GlyphKind.heart:
        canvas.drawPath(
          Path()
            ..moveTo(12, 20)
            ..cubicTo(5, 15.5, 3, 12, 3, 8.5)
            ..cubicTo(3, 5.5, 5.5, 3.5, 8.5, 3.5)
            ..cubicTo(10.5, 3.5, 12, 5.2, 12, 7.5)
            ..cubicTo(12, 5.2, 13.5, 3.5, 15.5, 3.5)
            ..cubicTo(18.5, 3.5, 21, 5.5, 21, 8.5)
            ..cubicTo(21, 12, 19, 15.5, 12, 20)
            ..close(),
          paint,
        );
      case GlyphKind.gift:
        _roundedRect(canvas, const Rect.fromLTWH(5, 10, 14, 9), 1.5, paint);
        canvas.drawLine(const Offset(5, 13), const Offset(19, 13), paint);
        canvas.drawLine(const Offset(12, 10), const Offset(12, 4), paint);
        canvas.drawLine(const Offset(4, 10), const Offset(20, 10), paint);
        canvas.drawLine(const Offset(7.5, 4), const Offset(16.5, 4), paint);
      case GlyphKind.bolt:
        canvas.drawPath(
          Path()
            ..moveTo(13.5, 2.5)
            ..lineTo(6.5, 13)
            ..lineTo(11, 13)
            ..lineTo(9.5, 21.5)
            ..lineTo(17.5, 10.5)
            ..lineTo(13, 10.5)
            ..close(),
          paint,
        );
      case GlyphKind.droplet:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..cubicTo(16.5, 10.5, 18.5, 14.5, 18.5, 18)
            ..cubicTo(18.5, 20.5, 17, 22, 15, 22)
            ..cubicTo(13.5, 22, 12, 21, 12, 21)
            ..cubicTo(12, 21, 10.5, 22, 9, 22)
            ..cubicTo(7, 22, 5.5, 20.5, 5.5, 18)
            ..cubicTo(5.5, 14.5, 7.5, 10.5, 12, 3)
            ..close(),
          paint,
        );
      case GlyphKind.flame:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..cubicTo(15.5, 8, 19.5, 10.5, 19.5, 15.5)
            ..cubicTo(19.5, 19.5, 16, 21.5, 12, 21.5)
            ..cubicTo(8, 21.5, 4.5, 19.5, 4.5, 15.5)
            ..cubicTo(4.5, 12.5, 7, 10, 9, 8)
            ..cubicTo(10, 7, 10.5, 5, 12, 3)
            ..close(),
          paint,
        );
      case GlyphKind.wifi:
        for (var i = 0; i < 3; i++) {
          final radius = 3.2 + i * 3.4;
          canvas.drawArc(
            Rect.fromCircle(center: const Offset(12, 16.5), radius: radius),
            -1.05,
            2.1,
            false,
            paint,
          );
        }
        canvas.drawCircle(const Offset(12, 16.5), 1.2, fill);
      case GlyphKind.phone:
        _roundedRect(canvas, const Rect.fromLTWH(7, 3, 10, 18), 2.4, paint);
        canvas.drawLine(const Offset(10.5, 17.5), const Offset(13.5, 17.5), paint);
        canvas.drawLine(const Offset(11.5, 5.5), const Offset(12.5, 5.5), paint);
      case GlyphKind.cart:
        canvas.drawCircle(const Offset(7, 19), 2.2, paint);
        canvas.drawCircle(const Offset(17, 19), 2.2, paint);
        canvas.drawPath(
          Path()
            ..moveTo(4, 8)
            ..lineTo(20, 8)
            ..lineTo(17, 15)
            ..lineTo(7, 15)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(12, 8), const Offset(12, 4), paint);
      case GlyphKind.leaf:
        canvas.drawPath(
          Path()
            ..moveTo(20, 4)
            ..cubicTo(15, 7, 10, 11, 6, 19)
            ..cubicTo(11, 16, 16, 12, 20, 4)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(8, 18), const Offset(17, 9), paint);
      case GlyphKind.bus:
        _roundedRect(canvas, const Rect.fromLTWH(5, 4, 14, 14), 2, paint);
        canvas.drawLine(const Offset(5, 10), const Offset(19, 10), paint);
        canvas.drawLine(const Offset(8, 4), const Offset(8, 7), paint);
        canvas.drawLine(const Offset(16, 4), const Offset(16, 7), paint);
        canvas.drawCircle(const Offset(8, 18), 1.8, paint);
        canvas.drawCircle(const Offset(16, 18), 1.8, paint);
      case GlyphKind.fuel:
        _roundedRect(canvas, const Rect.fromLTWH(8, 4, 8, 14), 1.6, paint);
        canvas.drawLine(const Offset(12, 4), const Offset(12, 2), paint);
        canvas.drawLine(const Offset(8, 12), const Offset(3, 12), paint);
        canvas.drawLine(const Offset(3, 12), const Offset(3, 16), paint);
        canvas.drawLine(const Offset(3, 16), const Offset(8, 16), paint);
      case GlyphKind.cross:
        _roundedRect(canvas, const Rect.fromLTWH(8.5, 4, 7, 16), 2.4, paint);
        canvas.drawLine(const Offset(4, 9), const Offset(20, 9), paint);
      case GlyphKind.book:
        canvas.drawPath(
          Path()
            ..moveTo(12, 6)
            ..lineTo(20, 10)
            ..lineTo(20, 18)
            ..lineTo(12, 22)
            ..lineTo(4, 18)
            ..lineTo(4, 10)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(12, 6), const Offset(12, 22), paint);
      case GlyphKind.shirt:
        canvas.drawPath(
          Path()
            ..moveTo(7, 4)
            ..lineTo(4, 6)
            ..lineTo(2, 11)
            ..lineTo(7, 13)
            ..lineTo(7, 21)
            ..lineTo(17, 21)
            ..lineTo(17, 13)
            ..lineTo(22, 11)
            ..lineTo(20, 6)
            ..lineTo(17, 4)
            ..lineTo(12, 8)
            ..close(),
          paint,
        );
      case GlyphKind.play:
        _roundedRect(canvas, const Rect.fromLTWH(5, 6, 14, 12), 3, paint);
        canvas.drawPath(
          Path()
            ..moveTo(12, 11)
            ..lineTo(17, 14)
            ..lineTo(12, 17)
            ..close(),
          paint,
        );
      case GlyphKind.wrench:
        canvas.drawPath(
          Path()
            ..moveTo(14.5, 3.5)
            ..lineTo(20.5, 9.5)
            ..arcToPoint(
              const Offset(14.5, 20.5),
              radius: const Radius.circular(7),
              clockwise: false,
            )
            ..lineTo(14.5, 20.5)
            ..lineTo(14.5, 3.5)
            ..close(),
          paint,
        );
      case GlyphKind.baby:
        canvas.drawCircle(const Offset(12, 8), 4.4, paint);
        _roundedRect(canvas, const Rect.fromLTWH(7, 15, 10, 7), 3.5, paint);
      case GlyphKind.cup:
        canvas.drawPath(
          Path()
            ..moveTo(6, 7)
            ..lineTo(18, 7)
            ..lineTo(16.5, 20)
            ..lineTo(7.5, 20)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(19, 9), const Offset(19, 13), paint);
        canvas.drawArc(Rect.fromCircle(center: const Offset(19, 14), radius: 2.2), -1.2, 1.9, false, paint);
        canvas.drawLine(const Offset(9, 12), const Offset(15, 12), paint);
      case GlyphKind.paw:
        canvas.drawCircle(const Offset(12, 13), 4.4, paint);
        for (final dx in <double>[-6.5, -2, 2, 6.5]) {
          canvas.drawCircle(Offset(12 + dx, 8.5), 1.9, paint);
        }
      case GlyphKind.pill:
        canvas.drawPath(
          Path()
            ..moveTo(4, 12)
            ..cubicTo(4, 8.5, 8.5, 5.5, 12, 5.5)
            ..cubicTo(15.5, 5.5, 20, 8.5, 20, 12)
            ..cubicTo(20, 15.5, 15.5, 18.5, 12, 18.5)
            ..cubicTo(8.5, 18.5, 4, 15.5, 4, 12)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(6, 12), const Offset(18, 12), paint);
      case GlyphKind.car:
        canvas.drawPath(
          Path()
            ..moveTo(3, 16)
            ..lineTo(6, 10)
            ..lineTo(10, 10)
            ..lineTo(14, 5)
            ..lineTo(21, 5)
            ..lineTo(21, 16)
            ..lineTo(18, 16)
            ..lineTo(18, 19)
            ..lineTo(6, 19)
            ..lineTo(6, 16)
            ..close(),
          paint,
        );
        canvas.drawCircle(const Offset(8, 19.5), 1.8, paint);
        canvas.drawCircle(const Offset(16, 19.5), 1.8, paint);
      case GlyphKind.tools:
        canvas.drawLine(const Offset(4, 20), const Offset(12, 12), paint);
        canvas.drawLine(const Offset(16, 8), const Offset(20, 12), paint);
        _roundedRect(canvas, const Rect.fromLTWH(10.5, 10.5, 5, 5), 1.2, paint);
      case GlyphKind.target:
        canvas.drawCircle(const Offset(12, 12), 8.5, paint);
        canvas.drawCircle(const Offset(12, 12), 4.5, paint);
        canvas.drawCircle(const Offset(12, 12), 1.2, fill);
      case GlyphKind.mapPin:
        canvas.drawPath(
          Path()
            ..moveTo(12, 21)
            ..cubicTo(16.5, 16, 19, 12.5, 19, 9)
            ..cubicTo(19, 5.5, 15.5, 3, 12, 3)
            ..cubicTo(8.5, 3, 5, 5.5, 5, 9)
            ..cubicTo(5, 12.5, 7.5, 16, 12, 21)
            ..close(),
          paint,
        );
        canvas.drawCircle(const Offset(12, 9), 2.6, fill);
      case GlyphKind.pawPrint:
        canvas.drawCircle(const Offset(12, 13), 4.4, paint);
        for (final dx in <double>[-6.5, -2, 2, 6.5]) {
          canvas.drawCircle(Offset(12 + dx, 8.5), 1.9, paint);
        }
      case GlyphKind.trash:
        _roundedRect(canvas, const Rect.fromLTWH(6, 7, 12, 13), 2, paint);
        canvas.drawLine(const Offset(9, 7), const Offset(9, 4), paint);
        canvas.drawLine(const Offset(15, 7), const Offset(15, 4), paint);
        canvas.drawLine(const Offset(9, 10), const Offset(15, 10), paint);
    }
  }

  void _roundedRect(Canvas canvas, Rect rect, double radius, Paint paint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;

  double _cos(double value) => math.cos(value);
  double _sin(double value) => math.sin(value);
}
