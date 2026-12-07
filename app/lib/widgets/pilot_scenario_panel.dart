import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/design_system.dart';
import 'common.dart';

/// Mirrors the dose accounting in ml/planning.py for the local what-if.
class PilotScenario {
  const PilotScenario({
    required this.demand,
    required this.stock,
    required this.capacity,
  });

  static const committed = 20;
  static const inbound = 30;
  static const dailyConsumption = 25;
  static const leadDays = 4;
  static const safetyStock = 30;

  final int demand;
  final int stock;
  final int capacity;

  int get available => math.max(0, stock - committed);
  int get feasible => math.min(demand, math.min(capacity, available));
  int get gap => demand - feasible;
  int get position => stock + inbound - committed;
  int get reorderPoint => dailyConsumption * leadDays + safetyStock;
  bool get reviewNeeded => position <= reorderPoint;
}

class PilotScenarioPanel extends StatefulWidget {
  const PilotScenarioPanel({super.key});

  @override
  State<PilotScenarioPanel> createState() => _PilotScenarioPanelState();
}

class _PilotScenarioPanelState extends State<PilotScenarioPanel> {
  final _demand = TextEditingController(text: '120');
  final _stock = TextEditingController(text: '110');
  final _capacity = TextEditingController(text: '100');

  @override
  void dispose() {
    _demand.dispose();
    _stock.dispose();
    _capacity.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    _demand.text = '120';
    _stock.text = '110';
    _capacity.text = '100';
  });

  @override
  Widget build(BuildContext context) {
    final demand = int.tryParse(_demand.text);
    final stock = int.tryParse(_stock.text);
    final capacity = int.tryParse(_capacity.text);
    final scenario = demand == null || stock == null || capacity == null
        ? null
        : PilotScenario(demand: demand, stock: stock, capacity: capacity);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Simulador de jornada',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Escenario hipotético en dosis',
            style: TextStyle(color: context.vp.textMuted),
          ),
          const SizedBox(height: 16),
          _field(_demand, 'Demanda adicional', 'pilot-demand'),
          const SizedBox(height: 10),
          _field(_stock, 'Stock utilizable', 'pilot-stock'),
          const SizedBox(height: 10),
          _field(_capacity, 'Capacidad restante', 'pilot-capacity'),
          const SizedBox(height: 12),
          if (scenario == null)
            const Text('Completa las tres cantidades para simular la jornada.')
          else
            _ScenarioResult(scenario),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            title: const Text('Supuestos del escenario'),
            children: [
              Text(
                '20 dosis comprometidas, 30 por recibir, consumo medio de '
                '25 dosis al día, 4 días de entrega y 30 dosis de seguridad.',
                style: TextStyle(color: context.vp.textMuted, height: 1.4),
              ),
            ],
          ),
          TextButton(
            onPressed: _reset,
            child: const Text('Restablecer ejemplo'),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, String key) =>
      TextField(
        key: ValueKey(key),
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(7),
        ],
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );
}

class _ScenarioResult extends StatelessWidget {
  const _ScenarioResult(this.scenario);

  final PilotScenario scenario;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.vp.brandSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              _result(numberLabel(scenario.feasible), 'Dosis factibles'),
              _result(numberLabel(scenario.gap), 'Dosis sin cubrir'),
            ],
          ),
          const Divider(height: 20),
          Text(
            scenario.reviewNeeded
                ? 'Revisar reposición'
                : 'Por encima del umbral',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 3),
          Text(
            'Posición ${numberLabel(scenario.position)} · umbral ${numberLabel(scenario.reorderPoint)} dosis',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _result(String number, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        number,
        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
      ),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );
}
