import 'package:flutter/material.dart';
import '../core/mock_prediction_data.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/forest_visualization.dart';
import '../widgets/page_shell.dart';
import '../widgets/prediction_chart.dart';

class PredictiveAnalysisScreen extends StatelessWidget {
  const PredictiveAnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Análisis predictivo',
    back: true,
    navIndex: 3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Predicción de afluencia para campañas de vacunación',
          style: TextStyle(color: muted, fontSize: 15),
        ),
        const SizedBox(height: 12),
        const Notice(
          'Prototipo visual · Todos los valores de afluencia son simulados. '
          'No representan una predicción real ni deben usarse para planificar recursos. '
          'La forma de la semana sigue el patrón real de vacunación en Bolivia.',
        ),
        const SizedBox(height: 14),
        const _AnalysisSectionTitle(
          'Resumen de predicción',
          Icons.summarize_outlined,
        ),
        const _PredictionSummary(),
        const SizedBox(height: 14),
        const _AnalysisSectionTitle(
          'Afluencia por día',
          Icons.bar_chart_outlined,
        ),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Semana de ejemplo · personas estimadas (simulación)',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              const PredictionChart(days: SimulatedPrediction.days),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(width: 10, height: 10, color: ink),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Día de mayor afluencia simulada',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _AnalysisSectionTitle(
          'Variables de entrada',
          Icons.tune_outlined,
        ),
        const Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Datos que podrían alimentar el modelo',
                style: TextStyle(
                  color: ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 12),
              _InputVariable(Icons.event_outlined, 'Fecha de la jornada'),
              _InputVariable(Icons.calendar_view_week, 'Día de la semana'),
              _InputVariable(Icons.location_on_outlined, 'Punto de vacunación'),
              _InputVariable(
                Icons.history,
                'Registros históricos de afluencia',
              ),
              _InputVariable(
                Icons.groups_outlined,
                'Capacidad operativa del establecimiento',
              ),
              _InputVariable(Icons.campaign_outlined, 'Tipo de campaña'),
              _InputVariable(Icons.undo_outlined, 'Dosis del día anterior'),
              _InputVariable(
                Icons.replay_outlined,
                'Dosis del mismo día de la semana pasada',
              ),
              _InputVariable(
                Icons.ssid_chart_outlined,
                'Promedio de los últimos 7 días',
              ),
              SizedBox(height: 8),
              Text(
                'Las tres últimas miden el nivel reciente: sin ellas el bosque '
                'no sigue la tendencia de una campaña y no supera a la línea '
                'base. El resto son una propuesta por validar.',
                style: TextStyle(color: muted, fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _AnalysisSectionTitle(
          'Cómo funcionaría el modelo',
          Icons.account_tree_outlined,
        ),
        Panel(
          child: ForestVisualization(
            estimatedPeople: SimulatedPrediction.dailyAverage,
          ),
        ),
        const SizedBox(height: 14),
        const _AnalysisSectionTitle(
          'Estado del modelo',
          Icons.fact_check_outlined,
        ),
        const Panel(
          child: Column(
            children: [
              _StatusRow('Tipo previsto', 'Random Forest Regressor'),
              _StatusRow('Estado', 'Prototipo visual'),
              _StatusRow('Fuente de la pantalla', 'Simulación'),
              _StatusRow('Datos para validar', '589 días reales de Bolivia'),
              _StatusRow('Línea base a batir', 'MAE 2.297 · 31 % del promedio'),
              _StatusRow('Entrenamiento', 'Pendiente'),
              _StatusRow('Validación', 'Pendiente'),
              _StatusRow('MAE', 'No disponible'),
              _StatusRow('RMSE', 'No disponible'),
              _StatusRow('R²', 'No disponible', last: true),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AnalysisSectionTitle extends StatelessWidget {
  const _AnalysisSectionTitle(this.title, this.icon);

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icon, color: green, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: ink,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PredictionSummary extends StatelessWidget {
  const _PredictionSummary();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: _SummaryTile(
              icon: Icons.groups_outlined,
              value: numberLabel(SimulatedPrediction.weeklyTotal),
              label: 'Personas esta semana',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _SummaryTile(
              icon: Icons.timeline_outlined,
              value: '${SimulatedPrediction.dailyAverage}',
              label: 'Promedio diario',
            ),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: _SummaryTile(
              icon: Icons.trending_up,
              value: '${SimulatedPrediction.peakDay.people}',
              label: 'Máximo diario',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _SummaryTile(
              icon: Icons.today_outlined,
              value: SimulatedPrediction.peakDay.name,
              label: 'Mayor afluencia',
            ),
          ),
        ],
      ),
      Panel(
        child: Row(
          children: [
            const CircleMark(icon: Icons.location_on_outlined, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Punto seleccionado · simulación',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  Text(
                    SimulatedPrediction.center,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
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

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: green, size: 22),
        const SizedBox(height: 8),
        Text(
          value,
          maxLines: 1,
          style: const TextStyle(
            color: ink,
            fontSize: 25,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(label, style: const TextStyle(color: muted, fontSize: 12)),
      ],
    ),
  );
}

class _InputVariable extends StatelessWidget {
  const _InputVariable(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, color: green, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: const TextStyle(color: ink, fontSize: 13)),
        ),
      ],
    ),
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow(this.label, this.value, {this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: muted, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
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
