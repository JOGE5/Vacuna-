import 'package:flutter/material.dart';
import '../core/healthcare_operations_repository.dart';
import '../core/reorder_projection.dart';

class OperationalLogisticsScreen extends StatefulWidget {
  const OperationalLogisticsScreen({super.key, required this.rpc, required this.isAdmin, this.verifyMfa});
  final OperationalRpc rpc;
  final bool isAdmin;
  final Future<void> Function()? verifyMfa;
  @override
  State<OperationalLogisticsScreen> createState() => _OperationalLogisticsScreenState();
}

class _OperationalLogisticsScreenState extends State<OperationalLogisticsScreen> {
  Map<String, dynamic>? panel;
  int? center, product;
  List<Map<String, dynamic>> protocols = [];
  bool loadedProtocols = false;
  bool busy = true;
  String? message;
  bool failed = false;

  List<Map<String, dynamic>> rows(String key) =>
      ((panel?[key] as List?) ?? []).map((v) => Map<String, dynamic>.from(v as Map)).toList();

  @override
  void initState() {
    super.initState();
    _run(_refresh);
  }

  Future<void> _run(Future<void> Function() task) async {
    if (!mounted) return;
    setState(() { busy = true; message = null; failed = false; });
    try {
      await task();
    } catch (_) {
      if (mounted) setState(() {
        panel = null;
        protocols = [];
        loadedProtocols = false;
        failed = true;
        message = 'No se confirmó la operación. Actualiza y revisa los registros. '
            'Si repites una recepción o solicitud usa exactamente la misma referencia.';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _refresh() async {
    final data = Map<String, dynamic>.from(await widget.rpc('sal_panel_logistico', {}) as Map);
    if (!mounted) return;
    setState(() {
      panel = data;
      if (!rows('sedes').any((r) => r['id'] == center)) center = null;
      if (!rows('productos').any((r) => r['id'] == product)) product = null;
      protocols = [];
      loadedProtocols = false;
    });
  }

  Future<Map<String, String>?> _input(String title, List<String> labels) async {
    final values = <String, String>{};
    final key = GlobalKey<FormState>();
    return showDialog<Map<String, String>>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Form(key: key, child: Column(
            mainAxisSize: MainAxisSize.min,
            children: labels.map((label) {
              final decimal = label == 'Consumo diario medio';
              final number = decimal || ['Cantidad', 'Aceptadas', 'Retenidas', 'Rechazadas', 'Contadas',
                'Plazo en días', 'Stock de seguridad', 'Utilizables', 'Entrantes confirmadas', 'Comprometidas'].contains(label);
              return TextFormField(
                onSaved: (v) => values[label] = v?.trim() ?? '',
                decoration: InputDecoration(labelText: label),
                keyboardType: number ? TextInputType.numberWithOptions(decimal: decimal) : TextInputType.text,
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (decimal) {
                    final n = double.tryParse(text.replaceAll(',', '.'));
                    return n == null || !n.isFinite || n < 0 ? 'Número no negativo requerido' : null;
                  }
                  if (number) {
                    final n = int.tryParse(text);
                    return n == null || n < 0 || n > 2147483647 ? 'Entero no negativo requerido' : null;
                  }
                  if (label == 'Motivo de diferencia') return null;
                  if (label == 'Documento exacto') return text.length < 5 || text.length > 25 ? 'Entre 5 y 25 caracteres' : null;
                  if (text.length < 4 || text.length > 80) return 'Entre 4 y 80 caracteres';
                  return null;
                },
              );
            }).toList(),
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () {
              if (key.currentState!.validate()) {
                key.currentState!.save();
                Navigator.pop(ctx, Map<String, String>.of(values));
              }
            }, child: const Text('Revisé los datos · enviar')),
          ],
        ),
      );
  }

  Future<void> _submit(String function, Map<String, dynamic> params) => _run(() async {
    final result = Map<String, dynamic>.from(await widget.rpc(function, params) as Map);
    if (result['id'] == null || result['estado'] == null) throw StateError('Sin confirmación');
    await _refresh();
    if (mounted) setState(() => message = 'Servidor confirmó: ${result['estado']}');
  });

  Future<void> _request() async {
    final c = center, p = product;
    if (c == null || p == null) return;
    final input = await _input('Solicitar reposición externa', ['Referencia única de solicitud', 'Cantidad']);
    if (input == null || !mounted) return;
    await _submit('sal_reposicion_referencia', {
      'p_accion': 'solicitar', 'p_referencia': input['Referencia única de solicitud'],
      'p_datos': {'centro_id': c, 'producto_id': p, 'cantidad': int.parse(input['Cantidad']!)},
    });
  }

  Future<void> _manage(Map<String, dynamic> s, String action) async {
    final input = await _input(action == 'aprobar' ? 'Aprobar (0 = rechazar)' : 'Registrar despacho externo',
      ['Cantidad', if (action == 'despachar') 'Referencia externa' else 'Motivo de decisión']);
    if (input == null || !mounted) return;
    await _submit('sal_reposicion', {
      'p_accion': action, 'p_id': s['id'],
      'p_datos': {'cantidad': int.parse(input['Cantidad']!),
        if (action == 'despachar') 'referencia_externa': input['Referencia externa']
        else 'motivo': input['Motivo de decisión']},
    });
  }

  Future<void> _receive(Map<String, dynamic> s, Map<String, dynamic> lot) async {
    final input = await _input('Recepción del lote ${lot['codigo']}',
      ['Referencia única de recepción', 'Aceptadas', 'Retenidas', 'Rechazadas', 'Motivo de diferencia']);
    if (input == null || !mounted) return;
    await _submit('sal_reposicion_referencia', {
      'p_accion': 'recibir', 'p_solicitud': s['id'],
      'p_referencia': input['Referencia única de recepción'],
      'p_datos': {'lote_id': lot['id'], 'aceptadas': int.parse(input['Aceptadas']!),
        'retenidas': int.parse(input['Retenidas']!), 'rechazadas': int.parse(input['Rechazadas']!),
        'motivo': input['Motivo de diferencia']},
    });
  }

  Future<void> _cut(Map<String, dynamic> lot) => _run(() async {
    final result = Map<String, dynamic>.from(await widget.rpc('sal_corte_inventario', {
      'p_accion': 'consultar', 'p_lote': lot['id'],
    }) as Map);
    if (!mounted) return;
    if (result['estado'] == 'Sin apertura') {
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Abrir conciliación de jornada'),
        content: const Text('Captura el saldo actual del servidor como apertura del corte. No cambia inventario.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Abrir')),
        ],
      ));
      if (ok == true && mounted) {
        await widget.rpc('sal_corte_inventario', {'p_accion': 'abrir', 'p_lote': lot['id']});
        await _refresh();
        if (mounted) setState(() => message = 'Apertura registrada; consulta de nuevo para efectuar el corte.');
      }
    } else if (result['estado'] == 'Abierto') {
      final input = await _input('Corte · apertura ${result['apertura']} dosis', ['Contadas', 'Motivo de diferencia']);
      if (input == null || !mounted) return;
      await widget.rpc('sal_corte_inventario', {
        'p_accion': 'cortar', 'p_lote': lot['id'], 'p_contadas': int.parse(input['Contadas']!),
        'p_motivo': input['Motivo de diferencia'],
      });
      await _refresh();
      if (mounted) setState(() => message = 'Corte registrado; consulta el detalle. No se ajustó el inventario.');
    } else if (result['estado'] == 'Corte registrado') {
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Conciliación al corte'),
        content: Text('Apertura: ${result['apertura']}\nEntradas: ${result['entradas']}\nSalidas: ${result['salidas']}\n'
          'Saldo teórico: ${result['saldo_teorico']}\nSistema: ${result['saldo_sistema']}\nConteo: ${result['contadas']}\n'
          'Diferencia física: ${result['diferencia_fisica']}\nDiferencia de registro: ${result['diferencia_registro']}\n'
          'Motivo: ${result['motivo']}\nMovimientos posteriores: ${result['movimientos_posteriores'] == true ? "Sí" : "No"}'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
      ));
    } else {
      throw StateError('Corte no confirmado');
    }
  });

  Future<void> _noVaccination() async {
    final c = center;
    if (c == null) return;
    final input = await _input('Atención sin vacunación',
        ['Documento exacto', 'Referencia única de atención']);
    if (!mounted || input == null) return;
    await _run(() async {
      final patient = await widget.rpc('sal_piloto_contexto', {
        'p_documento': input['Documento exacto'], 'p_centro': c,
      });
      final reasons = (await widget.rpc('sal_motivos_no_vacunacion', {'p_centro': c}) as List);
      if (!mounted) return;
      if (patient == null || reasons.isEmpty) {
        setState(() => message = 'No hay paciente autorizado o motivos aprobados.');
        return;
      }
      int? chosen;
      bool identity = false;
      final selected = await showDialog<int>(context: context, builder: (ctx) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Confirmar no vacunación sintética'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            CheckboxListTile(value: identity, title: Text('Identidad verificada: ${(patient as Map)['nombre']}'),
              onChanged: (v) => update(() => identity = v ?? false)),
            DropdownButton<int>(isExpanded: true, value: chosen, hint: const Text('Motivo aprobado'),
              items: reasons.map((r) => DropdownMenuItem<int>(value: r['id'] as int,
                child: Text('${r['descripcion']}', overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => update(() => chosen = v)),
            const Text('No se descontará ninguna dosis. El motivo lo selecciona el personal autorizado.'),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: identity && chosen != null ? () => Navigator.pop(ctx, chosen) : null,
              child: const Text('Registrar atención')),
          ],
        ),
      ));
      if (!mounted || selected == null) return;
      final result = Map<String, dynamic>.from(await widget.rpc('sal_no_vacunacion_referencia', {
        'p_referencia': input['Referencia única de atención'], 'p_paciente': (patient as Map)['paciente_id'],
        'p_centro': c, 'p_motivo': selected,
      }) as Map);
      if (result['estado'] != 'No vacunada') throw StateError('Sin confirmación');
      await _refresh();
      if (mounted) setState(() => message = 'Atención sin vacunación confirmada. Inventario sin cambios.');
    });
  }

  Future<void> _projection() async {
    final input = await _input('Parámetros de reposición (dosis)', [
      'Consumo diario medio', 'Plazo en días', 'Stock de seguridad', 'Utilizables',
      'Entrantes confirmadas', 'Comprometidas',
    ]);
    if (!mounted || input == null) return;
    final p = ReorderProjection.calculate(
      meanDaily: double.tryParse(input['Consumo diario medio']!.replaceAll(',', '.')),
      leadDays: int.tryParse(input['Plazo en días']!),
      safety: int.tryParse(input['Stock de seguridad']!),
      usable: int.tryParse(input['Utilizables']!),
      confirmedIncoming: int.tryParse(input['Entrantes confirmadas']!),
      committed: int.tryParse(input['Comprometidas']!),
    );
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Estimación con parámetros ingresados'),
      content: Text(p == null ? 'No hay datos válidos suficientes.' :
        'Umbral: ${p.threshold.toStringAsFixed(1)} dosis\nPosición: ${p.position} dosis\n'
        'Alerta: ${p.alert ? "Sí" : "No"}\nBrecha al umbral: ${p.gap} dosis\n\n'
        'No es una cantidad definitiva de pedido. Requiere verificar ventana, unidades y compromisos antes de aprobar.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ));
  }

  Future<void> _protocols() => _run(() async {
    final p = rows('productos').firstWhere((r) => r['id'] == product);
    final result = await widget.rpc('sal_protocolos', {'p_centro': center, 'p_vacuna': p['vacuna_id']});
    if (mounted) setState(() {
      protocols = (result as List).map((r) => Map<String, dynamic>.from(r as Map))
          .where((r) => r['producto_id'] == product).toList();
      loadedProtocols = true;
    });
  });

  Widget _select(String label, int? value, List<Map<String, dynamic>> options,
      ValueChanged<int?> change) => DropdownButton<int>(
    isExpanded: true, value: value, hint: Text(label),
    items: options.map((r) => DropdownMenuItem<int>(
      value: r['id'] as int, child: Text('${r['nombre']}', overflow: TextOverflow.ellipsis),
    )).toList(),
    onChanged: busy ? null : change,
  );

  @override
  Widget build(BuildContext context) {
    final data = panel;
    final indicators = data?['indicadores'] as Map?;
    return Scaffold(
      appBar: AppBar(title: const Text('Operación sanitaria · piloto')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Solo entorno local y datos sintéticos. No utilizar en atención clínica.'),
        if (widget.verifyMfa != null)
          OutlinedButton(onPressed: busy ? null : () => _run(() async {
            await widget.verifyMfa!();
            await _refresh();
          }), child: const Text('Verificar autenticador TOTP')),

        if (busy) const LinearProgressIndicator(),
        if (message != null) Text(message!, style: TextStyle(color: failed ? Theme.of(context).colorScheme.error : null)),
        OutlinedButton(onPressed: busy ? null : () => _run(_refresh), child: const Text('Actualizar desde servidor')),
        if (data != null) ...[
          Text('Panel de jornada', style: Theme.of(context).textTheme.titleLarge),
          Text('Vacunaciones de hoy: ${indicators?['vacunaciones_hoy']}'),
          Text('Lotes agotados: ${indicators?['lotes_agotados']}'),
          Text('Lotes pendientes de habilitación: ${indicators?['lotes_pendientes']}'),
          Text('Reposiciones abiertas: ${indicators?['reposiciones_abiertas']}'),
          const Text('Inventario: hasta 100 lotes autorizados. La cantidad no incluye retenidos/rechazados.'),
          for (final l in rows('lotes')) ListTile(
            title: Text('${l['codigo']} · ${l['cantidad']} dosis'),
            subtitle: Text('${l['centro']} · ${l['estado_operativo']} · vence ${l['vence']}'),
            trailing: IconButton(tooltip: 'Conciliación al corte', onPressed: busy ? null : () => _cut(l), icon: const Icon(Icons.fact_check_outlined)),
          ),
          const Divider(),
          Text('Reposición y protocolos', style: Theme.of(context).textTheme.titleLarge),
          _select('Establecimiento', center, rows('sedes'), (v) => setState(() {
            center = v; loadedProtocols = false; protocols = [];
          })),
          OutlinedButton(onPressed: busy || center == null ? null : _noVaccination, child: const Text('Registrar no vacunación')),
          _select('Producto aprobado', product, rows('productos'), (v) => setState(() {
            product = v; loadedProtocols = false; protocols = [];
          })),
          if (rows('productos').isEmpty) const Text('No hay productos aprobados.'),
          OutlinedButton(onPressed: busy ? null : _projection, child: const Text('Calcular punto de reposición')),
          const Text('Sin pronóstico automático: ingresar parámetros validados y compromisos explícitos.'),
          FilledButton(onPressed: busy || center == null || product == null ? null : _request,
            child: const Text('Nueva solicitud de reposición')),
          OutlinedButton(onPressed: busy || center == null || product == null ? null : _protocols,
            child: const Text('Consultar protocolos aprobados')),
          if (loadedProtocols && protocols.isEmpty) const Text('Sin protocolos aprobados para esta presentación.'),
          for (final p in protocols) ListTile(title: Text('${p['titulo']} · ${p['version']}'),
            subtitle: Text('${p['fabricante']} · ${p['presentacion']}\nFuente: ${p['fuente']}\nRevisión: ${p['revisado_en']}')),
          const Divider(),
          Text('Solicitudes recientes (máx. 100)', style: Theme.of(context).textTheme.titleLarge),
          if (rows('solicitudes').isEmpty) const Text('Sin solicitudes registradas.'),
          for (final s in rows('solicitudes')) Card(child: Padding(padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s['producto']} · ${s['centro']}'),
              Text('${s['estado']} · solicitadas ${s['solicitadas']} · aprobadas ${s['aprobadas'] ?? "—"}'),
              Text('Despachadas ${s['despachadas'] ?? "—"} · recibidas ${s['recibidas']}'),
              if (widget.isAdmin && s['estado'] == 'Solicitada')
                OutlinedButton(onPressed: busy ? null : () => _manage(s, 'aprobar'), child: const Text('Aprobar / rechazar')),
              if (widget.isAdmin && s['estado'] == 'Aprobada')
                OutlinedButton(onPressed: busy ? null : () => _manage(s, 'despachar'), child: const Text('Registrar despacho externo')),
              if (['Despachada', 'Parcial'].contains(s['estado'])) ...[
                for (final lot in rows('lotes').where((l) => l['centro_id'] == s['centro_id'] && l['producto_id'] == s['producto_id']))
                  OutlinedButton(onPressed: busy ? null : () => _receive(s, lot), child: Text('Recibir en ${lot['codigo']}')),
              ],
            ]),
          )),
        ],
      ])),
    );
  }
}
