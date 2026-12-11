/// رسومات بيانية مرسومة بيدها — بلا مكتبات charts.
/// القواعد: بلا تدرجات بنفسجية/زرقاء، حواف متعتكرة قليلًا، وبلون صاحب
/// كل عملية، وتسميات مقروءة.
library;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// شريط أفقي/رأسي لمقارنة الفئات.
class HandDrawnBarChart extends StatelessWidget {
  const HandDrawnBarChart({
    super.key,
    required this.items,
    this.height = 180,
    this.barColor = AppColors.terracotta,
    this.labelColor,
    this.valueSuffix = 'ج',
    this.showValues = true,
  });

  /// (الاسم، القيمة)
  final List<(String, int)> items;
  final double height;
  final Color barColor;
  final Color? labelColor;
  final String valueSuffix;
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(child: Text('لا توجد بيانات لهذا الشهر', style: AppText.label())),
      );
    }
    final maxValue = items.map((item) => item.$2).fold<int>(1, (a, b) => a > b ? a : b);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (showValues)
                    Text(
                      items[i].$2.toString(),
                      style: AppText.label(color: labelColor ?? theme.colorScheme.onSurface.withOpacity(0.7)),
                    ),
                  const SizedBox(height: 4),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final barHeight = (constraints.maxHeight * (items[i].$2 / maxValue)).clamp(
                        3.0,
                        constraints.maxHeight.toDouble(),
                      );
                      return CustomPaint(
                        size: Size(constraints.maxWidth, barHeight),
                        painter: _BarPainter(
                          color: barColor,
                          index: i,
                          seed: items[i].$2,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    items[i].$1,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                  ),
                ],
              ),
            ),
            if (i != items.length - 1) const SizedBox(width: AppSpacing.xs),
          ],
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({required this.color, required this.index, required this.seed});

  final Color color;
  final int index;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(0.9)
      ..style = PaintingStyle.fill;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(1, 0, size.width - 2, size.height),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, paint);
    // خط تقسيم باليد داخل الشريط
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.35)
      ..strokeWidth = 1;
    final offset = ((seed + index * 7) % 5) * 0.18;
    canvas.drawLine(
      Offset(size.width * 0.25, size.height * (1 - offset)),
      Offset(size.width * 0.75, size.height * (1 - offset)),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      old.color != color || old.seed != seed;
}

/// مخطط دائري بأطباق ملوّنة.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.slices,
    this.size = 180,
    this.thickness = 26,
    this.centerLabel,
    this.centerValue,
  });

  final List<DonutSlice> slices;
  final double size;
  final double thickness;
  final String? centerLabel;
  final String? centerValue;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.value);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _DonutPainter(slices: slices, total: total, thickness: thickness),
          ),
          if (centerLabel != null || centerValue != null)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (centerValue != null)
                  Text(
                    centerValue!,
                    style: AppText.amount(size: 20, color: Theme.of(context).colorScheme.onSurface),
                  ),
                if (centerLabel != null)
                  Text(
                    centerLabel!,
                    style: AppText.label(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class DonutSlice {
  const DonutSlice({required this.value, required this.color, this.label});

  final double value;
  final Color color;
  final String? label;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.slices, required this.total, required this.thickness});

  final List<DonutSlice> slices;
  final double total;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) {
      canvas.drawCircle(
        size.center(Offset.zero),
        size.width / 2 - thickness / 2,
        Paint()..color = AppColors.surface,
      );
      return;
    }
    final center = size.center(Offset.zero);
    final outer = size.width / 2;
    final inner = outer - thickness;
    var start = -1.5708;
    for (final slice in slices) {
      final sweep = (slice.value / total) * 6.2832;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: (outer + inner) / 2),
        start + 0.02,
        sweep - 0.04,
        false,
        paint,
      );
      start += sweep;
    }
    canvas.drawCircle(center, inner * 0.62, Paint()..color = AppColors.surface);
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.slices != slices;
}

/// خط زمني صغير (منحنى المصروف يوميًا).
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.color = AppColors.terracotta,
    this.height = 56,
    this.fill = true,
  });

  final List<int> values;
  final Color color;
  final double height;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return SizedBox(height: height, child: const Center(child: Text('—')));
    }
    final max = values.fold<int>(1, (a, b) => a > b ? a : b);
    final min = values.fold<int>(0, (a, b) => a < b ? a : b);
    final range = (max - min).clamp(1, max);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(
          values: values,
          max: max,
          min: min,
          range: range,
          color: color,
          fill: fill,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.values,
    required this.max,
    required this.min,
    required this.range,
    required this.color,
    required this.fill,
  });

  final List<int> values;
  final int max;
  final int min;
  final int range;
  final Color color;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = size.width * (i / (values.length - 1));
      final y = size.height - (size.height * 0.15) -
          (size.height * 0.7) * ((values[i] - min) / range);
      points.add(Offset(x, y));
    }
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    if (fill) {
      final fillPath = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withOpacity(0.28), color.withOpacity(0.02)],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }
    canvas.drawPath(path, line);
    canvas.drawCircle(points.last, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) => old.values != values;
}

/// ميزان بصري لصفحة «سدّد لـ…» (المستحق مقابل الخزينة).
class BalanceScalePainter extends CustomPainter {
  const BalanceScalePainter({required this.leftWeight, required this.rightWeight, this.color});

  final double leftWeight;
  final double rightWeight;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 220.0;
    canvas.scale(scale);
    final paint = Paint()
      ..color = color ?? AppColors.teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(const Offset(110, 22), const Offset(110, 178), paint);
    canvas.drawLine(const Offset(42, 178), const Offset(178, 178), paint);
    canvas.drawCircle(const Offset(110, 182), 4, paint);

    final tilt = ((leftWeight - rightWeight) / (leftWeight + rightWeight + 1))
        .clamp(-0.35, 0.35)
        .toDouble();
    canvas.save();
    canvas.translate(110, 22);
    canvas.rotate(tilt);
    canvas.translate(-110, -22);
    canvas.drawLine(const Offset(50, 22), const Offset(170, 22), paint);
    canvas.drawLine(const Offset(50, 22), const Offset(50, 42), paint);
    canvas.drawLine(const Offset(170, 22), const Offset(170, 42), paint);
    canvas.drawArc(Rect.fromCircle(center: const Offset(50, 56), radius: 15), 0, 3.14, false, paint);
    canvas.drawArc(Rect.fromCircle(center: const Offset(170, 56), radius: 15), 0, 3.14, false, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BalanceScalePainter oldDelegate) =>
      oldDelegate.leftWeight != leftWeight || oldDelegate.rightWeight != rightWeight;
}
