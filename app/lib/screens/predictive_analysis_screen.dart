import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_store.dart';
import '../core/pilot_replay.dart';
import '../core/pilot_replay_data.g.dart';
import '../core/supabase_app_store.dart';
import '../design_system/design_system.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';
import '../widgets/pilot_chart.dart';
import '../widgets/pilot_scenario_panel.dart';

class PredictiveAnalysisScreen extends StatefulWidget {
  const PredictiveAnalysisScreen({
    super.key,
    this.replay = syntheticPilotReplay,
  });

  final PilotReplay replay;

  @override
  State<PredictiveAnalysisScreen> createState() =>
      _PredictiveAnalysisScreenState();
}

class _PredictiveAnalysisScreenState extends State<PredictiveAnalysisScreen> {
  String? _site, _vaccine;
  int? _selectedDay;
  int _horizon = 1;

  @override
  Widget build(BuildContext context) {
    final connected = StoreScope.of(context) is SupabaseAppStore;
    return PageShell(
      title: 'Análisis predictivo',
      back: true,
      navIndex: 3,
      maxWidth: 1040,
      child: connected
          ? const Panel(
              child: Text('Todavía no hay pronósticos aprobados por sede.'),
            )
          : _demo(),
    );
  }

  Widget _demo() {
    final series = widget.replay.series;
    if (series.isEmpty) {
      return const Panel(
        child: Text('Piloto sintético sin datos disponibles.'),
      );
    }
    final sites = series.map((s) => s.siteId).toSet().toList();
    final site = _site ?? sites.first;
    final local = series.where((s) => s.siteId == site).toList();
    final vaccines = local.map((s) => s.vaccineId).toSet().toList();
    final vaccine = _vaccine ?? vaccines.first;
    final selected = local.firstWhere((s) => s.vaccineId == vaccine);
    final filters = _ReplayFilters(
      site: site,
      sites: sites,
      vaccine: vaccine,
      vaccines: vaccines,
      horizon: _horizon,
      onSite: (value) => setState(() {
        _site = value;
        _vaccine = null;
        _selectedDay = null;
      }),
      onVaccine: (value) => setState(() {
        _vaccine = value;
        _selectedDay = null;
      }),
      onHorizon: (value) => setState(() => _horizon = value),
    );
    final chart = _history(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: context.vp.brandSubtle,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Piloto sintético',
                style: TextStyle(
                  color: context.vp.brand,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Dosis aplicadas por sede',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 5),
              Text(
                'Reproducción histórica y simulación de una jornada ficticia.',
                style: TextStyle(color: context.vp.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final forecast = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [filters, chart],
            );
            if (constraints.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [forecast, const PilotScenarioPanel()],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: forecast),
                const SizedBox(width: 14),
                const Expanded(child: PilotScenarioPanel()),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _history(PilotReplaySeries series) {
    final forecast = series.forecasts[_horizon];
    if (forecast == null ||
        forecast.isEmpty ||
        series.observed.length != forecast.length) {
      return const Panel(child: Text('Sin datos para este horizonte.'));
    }
    final paired = List.generate(
      forecast.length,
      (i) => i,
    ).lastIndexWhere((i) => series.observed[i] != null && forecast[i] != null);
    final index = (_selectedDay ?? math.max(0, paired)).clamp(
      0,
      forecast.length - 1,
    );
    final target = widget.replay.dayAt(index);
    final origin = target.subtract(Duration(days: _horizon));
    final score = series.score(_horizon);
    final percent = score.observed == 0
        ? 0
        : (100 * score.comparable / score.observed).round();
    final mae = score.mae?.toStringAsFixed(2).replaceAll('.', ',') ?? '—';
    final end = widget.replay.dayAt(forecast.length - 1);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pronóstico histórico',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Ingenuo semanal · ${_dayMonth(widget.replay.dayAt(0))} a ${shortDate(end)}',
            style: TextStyle(color: context.vp.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 22,
            runSpacing: 8,
            children: [
              _Metric('$mae dosis', 'MAE'),
              _Metric('$percent %', 'Cobertura comparable'),
              _Metric(
                '${score.comparable} de ${score.observed}',
                'Días observados evaluados',
              ),
            ],
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 15,
            runSpacing: 6,
            children: [
              _Legend('Dosis observadas', context.vp.brand, dashed: false),
              _Legend('Pronóstico', context.vp.chartSecondary, dashed: true),
            ],
          ),
          const SizedBox(height: 6),
          PilotChart(
            observed: series.observed,
            forecast: forecast,
            selected: index,
            onSelect: (value) => setState(() => _selectedDay = value),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: PilotChart.axisWidth,
              right: PilotChart.rightInset,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final tick in {
                  0,
                  forecast.length ~/ 3,
                  2 * forecast.length ~/ 3,
                  forecast.length - 1,
                })
                  Text(
                    _dayMonth(widget.replay.dayAt(tick)),
                    style: TextStyle(color: context.vp.textMuted, fontSize: 10),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                tooltip: 'Fecha anterior',
                visualDensity: VisualDensity.compact,
                onPressed: index == 0
                    ? null
                    : () => setState(() => _selectedDay = index - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  dateLabel(target),
                  key: const ValueKey('pilot-date'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Fecha siguiente',
                visualDensity: VisualDensity.compact,
                onPressed: index == forecast.length - 1
                    ? null
                    : () => setState(() => _selectedDay = index + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Text(
            'Corte del pronóstico: cierre del ${shortDate(origin)} · Bolivia',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.vp.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              Text(
                series.observed[index] == null
                    ? 'Sin observación'
                    : 'Observado: ${series.observed[index]} dosis',
                key: const ValueKey('pilot-observed'),
              ),
              Text(
                forecast[index] == null
                    ? 'Sin pronóstico para la fecha'
                    : 'Pronóstico: ${forecast[index]} dosis',
                key: const ValueKey('pilot-predicted'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _dayMonth(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';

class _ReplayFilters extends StatelessWidget {
  const _ReplayFilters({
    required this.site,
    required this.sites,
    required this.vaccine,
    required this.vaccines,
    required this.horizon,
    required this.onSite,
    required this.onVaccine,
    required this.onHorizon,
  });

  final String site, vaccine;
  final List<String> sites, vaccines;
  final int horizon;
  final ValueChanged<String> onSite, onVaccine;
  final ValueChanged<int> onHorizon;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final fields = [
              _filter('Sede', site, sites, const {
                'sim-sede-norte': 'Sede Norte',
                'sim-sede-sur': 'Sede Sur',
              }, onSite),
              _filter('Vacuna', vaccine, vaccines, const {
                'sim-bcg': 'BCG',
                'sim-pentavalente': 'Pentavalente',
              }, onVaccine),
            ];
            return constraints.maxWidth < 315
                ? Column(
                    children: [
                      fields.first,
                      const SizedBox(height: 10),
                      fields.last,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: fields.first),
                      const SizedBox(width: 10),
                      Expanded(child: fields.last),
                    ],
                  );
          },
        ),
        const SizedBox(height: 12),
        const Text('Horizonte', style: TextStyle(fontWeight: FontWeight.w700)),
        Wrap(
          spacing: 6,
          children: [
            for (final days in [1, 7, 14])
              ChoiceChip(
                label: Text(days == 1 ? '1 día' : '$days días'),
                selected: horizon == days,
                onSelected: (_) => onHorizon(days),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _filter(
    String label,
    String value,
    List<String> ids,
    Map<String, String> labels,
    ValueChanged<String> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('pilot-$label-$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final id in ids)
        DropdownMenuItem(value: id, child: Text(labels[id] ?? id)),
    ],
    onChanged: (next) {
      if (next != null) onChanged(next);
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      Text(label, style: TextStyle(color: context.vp.textMuted, fontSize: 12)),
    ],
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color, {required this.dashed});
  final String label;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dashed) ...[
        Container(color: color, width: 5, height: 2),
        const SizedBox(width: 3),
        Container(color: color, width: 5, height: 2),
      ] else
        Container(color: color, width: 13, height: 2),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(color: context.vp.textMuted, fontSize: 12)),
    ],
  );
}
