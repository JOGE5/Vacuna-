import 'package:flutter/material.dart';

import '../core/healthcare_operations_repository.dart';
import '../design_system/design_system.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';
import 'operational_vaccination_screen.dart';

class OperationalAgendaScreen extends StatefulWidget {
  const OperationalAgendaScreen({
    super.key,
    required this.rpc,
    required this.verifyMfa,
  });
  final OperationalRpc rpc;
  final Future<void> Function(BuildContext) verifyMfa;

  @override
  State<OperationalAgendaScreen> createState() =>
      _OperationalAgendaScreenState();
}

class _OperationalAgendaScreenState extends State<OperationalAgendaScreen> {
  final today = DateUtils.dateOnly(
    DateTime.now().toUtc().subtract(const Duration(hours: 4)),
  );
  late DateTime day = today;
  int? site;
  bool loading = true, assurance = false;
  String? error;
  List<Map<String, dynamic>> sites = [], appointments = [];

  List<Map<String, dynamic>> _rows(Object? value) => [
    for (final item in value as List) Map<String, dynamic>.from(item as Map),
  ];
  String _date(DateTime value) => value.toIso8601String().split('T').first;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run([Future<void> Function()? operation]) async {
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await operation?.call();
      final scope = _rows(await widget.rpc('sal_agenda_sedes', {}));
      final selected = scope.any((row) => row['id'] == site)
          ? site
          : scope.firstOrNull?['id'] as int?;
      final permitted = await widget.rpc('regional_aal2', {}) == true;
      final records = selected == null
          ? <Map<String, dynamic>>[]
          : _rows(
              await widget.rpc('cit_citas_centro', {
                'p_centro': selected,
                'p_dia': _date(day),
              }),
            );
      if (!mounted) return;
      setState(() {
        site = selected;
        sites = scope;
        assurance = permitted;
        appointments = records;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => error =
              'No se confirmó la operación. Comprueba la sede, los permisos y los datos ingresados.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: today.subtract(const Duration(days: 90)),
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked == null || !mounted) return;
    setState(() => day = picked);
    await _run();
  }

  Future<void> _register(Map<String, dynamic> row) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            OperationalVaccinationScreen(rpc: widget.rpc, appointment: row),
      ),
    );
    if (mounted) await _run();
  }

  Future<void> _configure() async {
    final fields = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _AgendaFields('Configurar horario semanal', {
        'Día de la semana (1 = lunes)': '',
        'Apertura (HH:mm)': '',
        'Cierre (HH:mm)': '',
        'Duración en minutos': '',
        'Cupos por franja': '',
      }),
    );
    if (fields == null || !mounted) return;
    await _run(() async {
      await widget.rpc('cit_configurar_agenda', {
        'p_centro': site,
        'p_dia': int.tryParse(fields['Día de la semana (1 = lunes)']!),
        'p_apertura': fields['Apertura (HH:mm)'],
        'p_cierre': fields['Cierre (HH:mm)'],
        'p_duracion_min': int.tryParse(fields['Duración en minutos']!),
        'p_capacidad': int.tryParse(fields['Cupos por franja']!),
      });
      if (mounted) toast(context, 'Horario semanal guardado.');
    });
  }

  Future<void> _campaign() async {
    final data = await widget.rpc('sal_agenda_vacunas', {});
    if (!mounted) return;
    final vaccines = _rows(data);
    final names = vaccines.map((row) => row['nombre'] as String).toList();
    if (names.isEmpty) return;
    final fields = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _AgendaFields('Crear campaña', {
        'Nombre de la campaña': '',
        'Vacuna': names.first,
        'Desde (AAAA-MM-DD)': _date(today),
        'Hasta (AAAA-MM-DD)': _date(today),
        'Meta de dosis': '',
        'Población objetivo': '',
      }, options: names),
    );
    if (fields == null || !mounted) return;
    await _run(() async {
      await widget.rpc('sal_guardar_campana', {
        'p_id': null,
        'p_centro': site,
        'p_vacuna': vaccines.firstWhere(
          (row) => row['nombre'] == fields['Vacuna'],
        )['id'],
        'p_nombre': fields['Nombre de la campaña'],
        'p_desde': fields['Desde (AAAA-MM-DD)'],
        'p_hasta': fields['Hasta (AAAA-MM-DD)'],
        'p_meta': int.tryParse(fields['Meta de dosis']!),
        'p_publico': fields['Población objetivo'],
      });
      if (mounted) toast(context, 'Campaña guardada.');
    });
  }

  Future<void> _generate() => _run(() async {
    final count = await widget.rpc('cit_generar_franjas', {
      'p_centro': site,
      'p_desde': _date(day),
      'p_hasta': _date(day.add(const Duration(days: 6))),
    });
    if (mounted) toast(context, 'Franjas nuevas: ' + count.toString());
  });

  @override
  Widget build(BuildContext context) => PageShell(
    title: 'Agenda y llegadas',
    back: true,
    maxWidth: 900,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Notice('Piloto local con datos sintéticos.', tone: VpTone.info),
        const SizedBox(height: VpSpace.md),
        Wrap(
          spacing: VpSpace.md,
          runSpacing: VpSpace.sm,
          children: [
            SizedBox(
              width: 284,
              child: DropdownButtonFormField<int>(
                key: ValueKey(site),
                initialValue: site,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Establecimiento'),
                items: [
                  for (final row in sites)
                    DropdownMenuItem(
                      value: row['id'] as int,
                      child: Text(
                        row['nombre'] as String,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: loading
                    ? null
                    : (value) {
                        setState(() => site = value);
                        _run();
                      },
              ),
            ),
            OutlinedButton.icon(
              onPressed: loading ? null : _pickDay,
              icon: const Icon(VpIcons.appointments),
              label: Text(_date(day)),
            ),
            IconButton(
              tooltip: 'Actualizar agenda',
              onPressed: loading ? null : () => _run(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: VpSpace.md),
        if (site != null)
          Wrap(
            spacing: VpSpace.sm,
            runSpacing: VpSpace.sm,
            children: [
              if (assurance) ...[
                OutlinedButton(
                  onPressed: loading ? null : _configure,
                  child: const Text('Configurar horario'),
                ),
                OutlinedButton(
                  onPressed: loading ? null : _generate,
                  child: const Text('Generar siete días'),
                ),
                OutlinedButton(
                  onPressed: loading
                      ? null
                      : () async {
                          try {
                            await _campaign();
                          } catch (_) {
                            if (mounted)
                              setState(
                                () => error =
                                    'No se pudo consultar el catálogo de vacunas.',
                              );
                          }
                        },
                  child: const Text('Crear campaña'),
                ),
              ] else
                OutlinedButton(
                  onPressed: loading
                      ? null
                      : () => _run(() => widget.verifyMfa(context)),
                  child: const Text('Verificar MFA para configurar'),
                ),
            ],
          ),
        const SizedBox(height: VpSpace.lg),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Notice(error!, warning: true),
        if (!loading && error == null && appointments.isEmpty)
          VpStateView.empty(
            title: site == null
                ? 'Sin sedes asignadas'
                : 'Sin citas en esta fecha',
          ),
        if (!loading && error == null)
          for (final row in appointments)
            Padding(
              padding: const EdgeInsets.only(bottom: VpSpace.sm),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [row['nombre'], row['codigo']].join(' · '),
                      style: context.vpText.titleMedium,
                    ),
                    Text([row['vacuna'], _schedule(row['inicio'])].join(' · ')),
                    const SizedBox(height: VpSpace.sm),
                    Wrap(
                      spacing: VpSpace.sm,
                      runSpacing: VpSpace.sm,
                      children: [
                        StatusBadge(switch (row['estado']) {
                          'confirmada' => 'Confirmada',
                          'llegada' => 'Llegada registrada',
                          'atendida' => 'Atendida',
                          'no_vacunado' => 'No vacunada',
                          'no_asistio' => 'No asistió',
                          _ => 'Cancelada',
                        }),
                        if (row['estado'] == 'confirmada' && day == today)
                          FilledButton(
                            onPressed: () => _run(() async {
                              await widget.rpc('cit_marcar_estado', {
                                'p_cita': row['id'],
                                'p_estado': 'llegada',
                              });
                            }),
                            child: const Text('Registrar llegada'),
                          ),
                        if (row['estado'] == 'llegada' && day == today)
                          FilledButton(
                            onPressed: () => _register(row),
                            child: const Text('Registrar vacunación'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );

  String _schedule(Object? raw) {
    final value = DateTime.parse(
      raw as String,
    ).toUtc().subtract(const Duration(hours: 4));
    return [
      value.hour,
      value.minute,
    ].map((n) => n.toString().padLeft(2, '0')).join(':');
  }
}

class _AgendaFields extends StatefulWidget {
  const _AgendaFields(this.title, this.initial, {this.options = const []});
  final String title;
  final Map<String, String> initial;
  final List<String> options;

  @override
  State<_AgendaFields> createState() => _AgendaFieldsState();
}

class _AgendaFieldsState extends State<_AgendaFields> {
  final form = GlobalKey<FormState>();
  late final values = Map<String, String>.from(widget.initial);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: form,
      child: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in values.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: VpSpace.sm),
                child: entry.key == 'Vacuna'
                    ? DropdownButtonFormField<String>(
                        initialValue: entry.value,
                        decoration: const InputDecoration(labelText: 'Vacuna'),
                        items: [
                          for (final name in widget.options)
                            DropdownMenuItem(value: name, child: Text(name)),
                        ],
                        onChanged: (value) => values[entry.key] = value!,
                      )
                    : TextFormField(
                        initialValue: entry.value,
                        decoration: InputDecoration(labelText: entry.key),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Campo obligatorio'
                            : null,
                        onSaved: (value) => values[entry.key] = value!.trim(),
                      ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            form.currentState!.save();
            Navigator.pop(context, values);
          }
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}
