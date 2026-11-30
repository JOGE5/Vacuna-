import 'package:flutter/material.dart';
import '../core/mock_prediction_data.dart';
import '../core/theme.dart';

/// Barras sencillas para el escenario visual, sin dependencia de gráficos.
class PredictionChart extends StatelessWidget {
  const PredictionChart({super.key, required this.days});

  final List<SimulatedDay> days;

  @override
  Widget build(BuildContext context) {
    final maximum = days.fold<int>(1, (a, b) => b.people > a ? b.people : a);
    return SizedBox(
      height: 160,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final day in days)
            Expanded(
              child: Semantics(
                label: '${day.name}: ${day.people} personas, dato simulado',
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '${day.people}',
                        maxLines: 1,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        height: day.people / maximum * 104,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: day == SimulatedPrediction.peakDay
                              ? ink
                              : green.withValues(alpha: .68),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        day.shortName,
                        maxLines: 1,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
