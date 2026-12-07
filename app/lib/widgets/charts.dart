import 'package:flutter/material.dart';
import '../design_system/tokens.dart';

class TrendChart extends StatelessWidget {
  const TrendChart({super.key});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 90,
        child: CustomPaint(
          size: const Size(double.infinity, 90),
          painter: _TrendPainter(context.vp),
        ),
      ),
      const Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Lun', style: TextStyle(fontSize: 12)),
          Text('Mar', style: TextStyle(fontSize: 12)),
          Text('Mié', style: TextStyle(fontSize: 12)),
          Text('Jue', style: TextStyle(fontSize: 12)),
          Text('Vie', style: TextStyle(fontSize: 12)),
          Text('Sáb', style: TextStyle(fontSize: 12)),
          Text('Dom', style: TextStyle(fontSize: 12)),
        ],
      ),
    ],
  );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.colors);
  final VpColors colors;
  @override
  void paint(Canvas canvas, Size size) {
    final points = [.8, .68, .78, .46, .49, .24, .47, .32, .02];
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = i * size.width / (points.length - 1),
          y = points[i] * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.brandSubtle, colors.surface],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.brand
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    for (var i = 1; i < points.length; i++) {
      canvas.drawCircle(
        Offset(i * size.width / (points.length - 1), points[i] * size.height),
        3,
        Paint()..color = colors.brand,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

class WeeklyBars extends StatelessWidget {
  const WeeklyBars({super.key, required this.values});
  final List<int> values;

  static List<int> axisTicks(int maximum) {
    if (maximum < 4) {
      return [for (var value = maximum; value >= 0; value--) value];
    }
    final step = (maximum + 3) ~/ 4;
    return [
      for (var multiplier = 4; multiplier >= 0; multiplier--) step * multiplier,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold<int>(1, (a, b) => b > a ? b : a);
    final ticks = axisTicks(maxValue);
    final scale = ticks.first;
    return SizedBox(
      height: 160,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final tick in ticks)
                  Text('$tick', style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          ...List.generate(
            values.length,
            (i) => Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${values[i]}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: context.vp.brand,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: values[i] / scale * 100,
                    margin: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: i == 3
                          ? context.vp.text
                          : context.vp.brand.withValues(alpha: .5 + i * .12),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Semana ${i + 1}', style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dos series comparadas sobre las mismas categorías, en barras horizontales.
/// Cada barra lleva su cifra al final: el color identifica la serie, pero el
/// dato se puede leer sin distinguirlo.
class GroupedBars extends StatelessWidget {
  const GroupedBars({
    super.key,
    required this.categories,
    required this.seriesA,
    required this.seriesB,
    required this.labelA,
    required this.labelB,
  });

  /// Nombre de cada categoría, de arriba abajo.
  final List<String> categories;

  /// Valor de cada serie por categoría; misma longitud que [categories].
  final List<int> seriesA, seriesB;
  final String labelA, labelB;

  @override
  Widget build(BuildContext context) {
    final top = [...seriesA, ...seriesB].fold<int>(1, (a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Key(context.vp.brand, labelA),
            const SizedBox(width: 14),
            _Key(context.vp.chartSecondary, labelB),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < categories.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    categories[i],
                    style: TextStyle(color: context.vp.textMuted, fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      _Bar(
                        value: seriesA[i],
                        top: top,
                        color: context.vp.brand,
                      ),
                      const SizedBox(height: 2),
                      _Bar(
                        value: seriesB[i],
                        top: top,
                        color: context.vp.chartSecondary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.top, required this.color});
  final int value, top;
  final Color color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Se reserva sitio para la cifra; la barra nunca la tapa.
      final track = box.maxWidth - 34;
      return Row(
        children: [
          Container(
            height: 16,
            width: value == 0 ? 2 : (track * value / top).clamp(3.0, track),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(4),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$value',
            style: TextStyle(
              color: context.vp.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    },
  );
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, color: color),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(color: context.vp.textMuted, fontSize: 12)),
    ],
  );
}
