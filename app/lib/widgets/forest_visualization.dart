import 'package:flutter/material.dart';
import '../core/theme.dart';

class ForestVisualization extends StatelessWidget {
  const ForestVisualization({super.key, required this.estimatedPeople});

  final int estimatedPeople;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const _FlowBox(icon: Icons.dataset_outlined, label: 'Datos de entrada'),
      const _FlowArrow(),
      Row(
        children: [
          for (var index = 1; index <= 3; index++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: mint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(
                        height: 62,
                        width: 76,
                        child: CustomPaint(painter: _DecisionTreePainter()),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Árbol $index',
                        style: const TextStyle(
                          color: ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      const _FlowArrow(),
      const _FlowBox(icon: Icons.functions, label: 'Promedio de resultados'),
      const _FlowArrow(),
      _FlowBox(
        icon: Icons.people_outline,
        label: 'Afluencia estimada: $estimatedPeople personas',
        highlighted: true,
      ),
      const SizedBox(height: 12),
      const Text(
        'Un Random Forest real utiliza muchos árboles. Para estimar un número, '
        'RandomForestRegressor promedia las estimaciones de sus árboles.',
        textAlign: TextAlign.center,
        style: TextStyle(color: muted, fontSize: 12, height: 1.4),
      ),
    ],
  );
}

class _FlowBox extends StatelessWidget {
  const _FlowBox({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: highlighted ? mint : Colors.white,
      border: Border.all(color: highlighted ? green : const Color(0xFFDDE8E0)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: green, size: 19),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 5),
    child: Icon(Icons.arrow_downward, color: green, size: 18),
  );
}

class _DecisionTreePainter extends CustomPainter {
  const _DecisionTreePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = green
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final nodes = <Offset>[
      Offset(size.width / 2, 8),
      Offset(size.width / 4, 30),
      Offset(size.width * 3 / 4, 30),
      Offset(size.width / 8, 54),
      Offset(size.width * 3 / 8, 54),
      Offset(size.width * 5 / 8, 54),
      Offset(size.width * 7 / 8, 54),
    ];
    for (var i = 1; i < nodes.length; i++) {
      canvas.drawLine(nodes[(i - 1) ~/ 2], nodes[i], paint);
    }
    for (final node in nodes) {
      canvas.drawCircle(node, 5, Paint()..color = Colors.white);
      canvas.drawCircle(node, 5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
