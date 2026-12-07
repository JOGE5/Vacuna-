import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/design_system.dart';

class PilotChart extends StatelessWidget {
  const PilotChart({
    super.key,
    required this.observed,
    required this.forecast,
    required this.selected,
    required this.onSelect,
  });

  final List<int?> observed;
  final List<int?> forecast;
  final int selected;
  final ValueChanged<int> onSelect;

  static const axisWidth = 34.0;
  static const rightInset = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final usableWidth = constraints.maxWidth - axisWidth - rightInset;
      return Semantics(
        label:
            'Gráfico de dosis por día. Usa los controles de fecha '
            'para consultar observaciones y pronósticos.',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (event) {
            if (usableWidth <= 0) return;
            final fraction = (event.localPosition.dx - axisWidth) / usableWidth;
            onSelect(
              (fraction * (observed.length - 1)).round().clamp(
                0,
                observed.length - 1,
              ),
            );
          },
          child: CustomPaint(
            size: Size(constraints.maxWidth, 166),
            painter: _PilotPainter(observed, forecast, selected, context.vp),
          ),
        ),
      );
    },
  );
}

class _PilotPainter extends CustomPainter {
  _PilotPainter(this.observed, this.forecast, this.selected, this.colors);

  final VpColors colors;

  final List<int?> observed;
  final List<int?> forecast;
  final int selected;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      PilotChart.axisWidth,
      12,
      size.width - PilotChart.rightInset,
      size.height - 11,
    );
    if (plot.width <= 0 || observed.isEmpty) return;
    final peak = [...observed, ...forecast].whereType<int>().fold(0, math.max);
    final step = math.max(1, (peak / 3).ceil());
    final ceiling = 3 * step;
    final scaleX = plot.width / math.max(1, observed.length - 1);
    Offset at(int index, int value) => Offset(
      plot.left + index * scaleX,
      plot.bottom - value / ceiling * plot.height,
    );

    final grid = Paint()..color = colors.chartTrack;
    for (var value = 0; value <= ceiling; value += step) {
      final y = at(0, value).dy;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final label = TextPainter(
        text: TextSpan(
          text: '$value',
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 10,
            fontFamily: 'VacunaSans',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        Offset(plot.left - label.width - 6, y - label.height / 2),
      );
      label.dispose();
    }

    void drawSeries(List<int?> data, Color color, {required bool dashed}) {
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      var previous = false;
      for (var i = 0; i < data.length; i++) {
        final value = data[i];
        if (value == null) {
          previous = false;
          continue;
        }
        final point = at(i, value);
        if (previous) {
          path.lineTo(point.dx, point.dy);
        } else {
          path.moveTo(point.dx, point.dy);
          if (i + 1 == data.length || data[i + 1] == null) {
            canvas.drawCircle(point, 1.8, Paint()..color = color);
          }
        }
        previous = true;
      }
      if (!dashed) {
        canvas.drawPath(path, stroke);
        return;
      }
      for (final metric in path.computeMetrics()) {
        for (var start = 0.0; start < metric.length; start += 8) {
          canvas.drawPath(
            metric.extractPath(start, math.min(start + 4.5, metric.length)),
            stroke,
          );
        }
      }
    }

    final cursor = at(selected, 0).dx;
    canvas.drawLine(
      Offset(cursor, plot.top),
      Offset(cursor, plot.bottom),
      Paint()..color = colors.textMuted.withValues(alpha: .65),
    );
    drawSeries(observed, colors.brand, dashed: false);
    drawSeries(forecast, colors.chartSecondary, dashed: true);
    for (final (values, color) in [
      (observed, colors.brand),
      (forecast, colors.chartSecondary),
    ]) {
      final value = values[selected];
      if (value == null) continue;
      canvas.drawCircle(
        at(selected, value),
        4,
        Paint()..color = colors.surface,
      );
      canvas.drawCircle(at(selected, value), 2.8, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_PilotPainter old) =>
      old.observed != observed ||
      old.forecast != forecast ||
      old.selected != selected;
}
