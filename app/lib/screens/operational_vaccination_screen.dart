import 'package:flutter/material.dart';
import '../core/healthcare_operations_repository.dart';
import '../citizen/citizen_repository.dart';

/// Piloto exclusivamente local con datos sintéticos. El borrador permanece
/// en el servidor: no se guardan nombres, documentos ni datos clínicos en el
/// dispositivo. Tras un timeout se consulta el mismo borrador.
class OperationalVaccinationScreen extends StatefulWidget {
  const OperationalVaccinationScreen({
    super.key,
    required this.rpc,
    this.appointment,
  });
  final Map<String, dynamic>? appointment;
  final OperationalRpc rpc;

  @override
  State<OperationalVaccinationScreen> createState() =>
      _OperationalVaccinationScreenState();
}

class _OperationalVaccinationScreenState
    extends State<OperationalVaccinationScreen> {
  final document = TextEditingController();
  List<Map<String, dynamic>> campaigns = [];
  List<Map<String, dynamic>> lots = [];
  List<Map<String, dynamic>> products = [];
  Map<String, dynamic>? campaign, patient, lot, draft, product;
  String? dose;
  bool busy = true, ready = false, identity = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _run(_reload);
  }

  @override
  void dispose() {
    document.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _object(Object? data) =>
      data == null ? null : Map<String, dynamic>.from(data as Map);

  List<Map<String, dynamic>> _rows(Object? data) =>
      (data as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();

  Future<Map<String, dynamic>?> _draft(
    String action, [
    Map<String, dynamic> params = const {},
  ]) async => _object(
    await widget.rpc('sal_piloto_borrador', {'p_accion': action, ...params}),
  );

  Future<void> _run(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() {
          ready = false;
          error =
              'No se pudo confirmar la operación. Consulta el servidor '
              'antes de continuar; no repitas la aplicación física.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _reload() async {
    final current = await _draft('consultar');
    final available = current == null
        ? _rows(await widget.rpc('sal_piloto_contexto', {}))
        : <Map<String, dynamic>>[];
    if (!mounted) return;
    setState(() {
      draft = current;
      final appointment = widget.appointment;
      campaigns = appointment == null
          ? available
          : available
                .where((c) => c['id'] == appointment['campana_id'])
                .toList();
      campaign = patient = lot = product = null;
      lots = [];
      products = [];
      dose = null;
      document.text = widget.appointment?['documento'] as String? ?? '';
      identity = false;
      ready = true;
    });
  }

  Future<void> _selectCampaign(Map<String, dynamic>? value) async {
    setState(() {
      campaign = value;
      patient = lot = product = null;
      identity = false;
      lots = [];
      products = [];
    });
    if (value == null) return;
    await _run(() async {
      final data = await widget.rpc('sal_productos_operativos', {
        'p_centro_id': value['centro_id'],
        'p_vacuna_id': value['vacuna_id'],
      });
      if (mounted) setState(() => products = _rows(data));
    });
  }

  Future<void> _selectProduct(Map<String, dynamic>? value) async {
    setState(() {
      product = value;
      lot = null;
      lots = [];
    });
    if (value == null || campaign == null) return;
    await _run(() async {
      final data = await widget.rpc('sal_lotes_producto', {
        'p_centro_id': campaign!['centro_id'],
        'p_producto_id': value['id'],
      });
      if (mounted) setState(() => lots = _rows(data));
    });
  }

  Future<void> _findPatient() async {
    final c = campaign;
    if (c == null) return;
    setState(() {
      patient = null;
      identity = false;
    });
    await _run(() async {
      final result = _object(
        await widget.rpc('sal_piloto_contexto', {
          'p_documento': document.text.trim(),
          'p_centro': c['centro_id'],
        }),
      );
      if (!mounted) return;
      setState(() {
        patient = result;
        if (result == null) error = 'No se encontró el documento exacto.';
      });
    });
  }

  Future<void> _prepare() => _run(() async {
    final parameters = <String, dynamic>{
      'p_id': newRequestKey(),
      'p_paciente': patient!['paciente_id'],
      'p_campana': campaign!['id'],
      'p_lote': lot!['id'],
      'p_dosis': dose,
    };
    final appointment = widget.appointment;
    final result = appointment == null
        ? await _draft('preparar', parameters)
        : _object(
            await widget.rpc('sal_preparar_cita', {
              ...parameters,
              'p_cita': appointment['id'],
            }),
          );
    if (result == null) throw StateError('Borrador no confirmado');
    if (mounted) setState(() => draft = result);
  });

  Future<void> _act(String action) => _run(() async {
    final id = draft!['id'];
    final result = await _draft(action, {'p_id': id});
    if (action == 'confirmar') {
      if (result?['estado'] != 'confirmado' ||
          result?['respuesta'] is! Map ||
          (result!['respuesta'] as Map)['vacunacion_id'] is! int) {
        throw StateError('Confirmación incompleta');
      }
      if (mounted) setState(() => draft = result);
    } else {
      await _reload();
    }
  });

  @override
  Widget build(BuildContext context) {
    final d = draft;
    return Scaffold(
      appBar: AppBar(title: const Text('Registro operativo · piloto')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'SOLO PRUEBAS LOCALES CON DATOS SINTÉTICOS. No es un sistema '
              'clínico aprobado. No registra citas ni recomienda dosis.',
            ),
            if (widget.appointment case final appointment?)
              Text('Cita vinculada: ' + appointment['codigo'].toString()),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : () => _run(_reload),
              child: const Text('Consultar / recuperar del servidor'),
            ),
            if (ready && d != null) ...[
              const SizedBox(height: 16),
              Text(
                d['estado'] == 'confirmado'
                    ? 'Registro confirmado por el servidor'
                    : 'Revisión de operación pendiente',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text('Paciente: ${d['paciente']}'),
              Text('Campaña: ${d['campana']}'),
              Text('Lote: ${d['lote']}'),
              if (d['producto'] != null)
                Text('${d['producto']} · ${d['presentacion']}'),
              Text('Etiqueta registrada: ${d['dosis']}'),
              Text('Fecha: ${d['fecha']}'),
              if (d['estado'] == 'confirmado') ...[
                Text(
                  'Comprobante: ${(d['respuesta'] as Map)['vacunacion_id']}',
                ),
                FilledButton(
                  onPressed: busy ? null : () => _act('reconocer'),
                  child: const Text('Reconocer comprobante y continuar'),
                ),
              ] else ...[
                FilledButton(
                  onPressed: busy ? null : () => _act('confirmar'),
                  child: const Text('Confirmar registro sintético'),
                ),
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('¿Descartar borrador?'),
                              content: const Text(
                                'Solo si has comprobado que no corresponde registrar esta operación.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Volver'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Descartar'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true && mounted && !busy)
                            await _act('descartar');
                        },
                  child: const Text('Descartar borrador sin registrar'),
                ),
              ],
            ] else if (ready) ...[
              if (campaigns.isEmpty)
                const Text('No hay campañas activas autorizadas en esta sede.'),
              DropdownButton<Map<String, dynamic>>(
                isExpanded: true,
                value: campaign,
                hint: const Text('Seleccionar campaña'),
                items: campaigns
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(
                          '${c['nombre']} · ${c['centro']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: busy ? null : _selectCampaign,
              ),
              if (campaign != null) ...[
                TextField(
                  controller: document,
                  enabled: !busy,
                  readOnly: widget.appointment != null,
                  maxLength: 25,
                  decoration: const InputDecoration(
                    labelText: 'Documento exacto',
                  ),
                  onChanged: (_) => setState(() {
                    patient = null;
                    identity = false;
                  }),
                ),
                OutlinedButton(
                  onPressed: busy ? null : _findPatient,
                  child: const Text('Buscar paciente existente'),
                ),
                if (patient != null)
                  CheckboxListTile(
                    title: Text('Identidad verificada: ${patient!['nombre']}'),
                    value: identity,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => identity = v ?? false),
                  ),
                if (products.isEmpty)
                  const Text('No hay productos aprobados para esta vacuna.'),
                DropdownButton<Map<String, dynamic>>(
                  isExpanded: true,
                  value: product,
                  hint: const Text('Producto y presentación'),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            '${p['nombre']} · ${p['presentacion']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy ? null : _selectProduct,
                ),
                if (product != null && lots.isEmpty)
                  const Text('No hay lotes habilitados disponibles.'),
                DropdownButton<Map<String, dynamic>>(
                  isExpanded: true,
                  value: lot,
                  hint: const Text('Lote (orden por vencimiento)'),
                  items: lots
                      .map(
                        (l) => DropdownMenuItem(
                          value: l,
                          child: Text(
                            '${l['codigo']} · ${l['vence']} · ${l['cantidad']} dosis',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy ? null : (v) => setState(() => lot = v),
                ),
                DropdownButton<String>(
                  isExpanded: true,
                  value: dose,
                  hint: const Text('Etiqueta de dosis registrada'),
                  items: ['Dosis 1', 'Dosis 2', 'Dosis de refuerzo']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: busy ? null : (v) => setState(() => dose = v),
                ),
                FilledButton(
                  onPressed:
                      busy ||
                          !identity ||
                          patient == null ||
                          lot == null ||
                          dose == null
                      ? null
                      : _prepare,
                  child: const Text('Preparar registro sintético'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
