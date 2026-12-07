import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_store.dart';
import '../core/regional_demo.dart';
import '../core/mock_prediction_data.dart';
import '../core/supabase_app_store.dart';
import '../core/supabase_config.dart';
import '../core/descargas.dart';
import '../design_system/design_system.dart';

/// Coordinación e identidades: vistas distintas según el rol verificado.
/// La maqueta no ejecuta RPC ni presenta números operativos inventados.
class RegionalScreen extends StatefulWidget {
  const RegionalScreen({super.key});
  @override
  State<RegionalScreen> createState() => _RegionalScreenState();
}

class _RegionalScreenState extends State<RegionalScreen> {
  int tab = 0, generation = 0;
  String? municipality;
  int? center;
  int days = 30;
  bool busy = false;
  String? error;
  String? loadedFor;
  bool? aal2;
  List<Map<String, dynamic>> centers = [], rows = [], accounts = [], requests = [], alerts = [], audit = [];
  Map<String, dynamic>? dashboard;
  AppStore get store => StoreScope.of(context);
  bool get demo => store is! SupabaseAppStore;
  bool previewIdentity = false;
  bool get identity => demo ? previewIdentity : store.currentUser.role == 'Administrador';
  bool get siteManager => !demo && store.currentUser.role == 'Responsable de sede';
  List<String> get labels => siteManager ? ['Reposición'] : identity
      ? ['Resumen', 'Establecimientos', 'Cuentas', 'Auditoría']
      : ['Resumen', 'Establecimientos', 'Reposición', 'Alertas', 'Reportes', 'Predicción', 'Auditoría'];
  List<IconData> get icons => siteManager ? [Icons.local_shipping_outlined] : identity
      ? [Icons.dashboard_outlined, Icons.local_hospital_outlined, Icons.people_outline, Icons.history]
      : [Icons.dashboard_outlined, Icons.local_hospital_outlined, Icons.local_shipping_outlined, Icons.notifications_outlined, Icons.bar_chart, Icons.insights, Icons.history];
  SupabaseClient get client => VacunaSupabase.client;
  String dateText(DateTime date) => date.toIso8601String().split('T').first;
  List<Map<String,dynamic>> list(dynamic value) => (value as List).map((e) => Map<String,dynamic>.from(e as Map)).toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = store.currentUser.id;
    if (loadedFor == id) return;
    loadedFor = id;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) refresh(); });
  }

  Future<void> refresh() async {
    final g = ++generation;
    setState(() { busy = !demo; error = null; dashboard = null; rows = []; centers = []; accounts = []; requests = []; alerts = []; audit = []; aal2 = null; });
    if (demo) {
      final d = RegionalDemo.of(store);
      final m = d.metrics(municipality, center, days);
      setState(() { centers=d.centers; accounts=d.accounts; requests=d.requests; alerts=d.alerts; audit=d.audit; dashboard=m; rows=list(m['sedes']); aal2=true; });
      return;
    }
    final account = store.currentUser.id;
    try {
      final role = await client.rpc('regional_rol');
      if (role != store.currentUser.role || !['Coordinador','Administrador','Responsable de sede'].contains(role)) {
        throw StateError('Acceso no verificado');
      }
      final scoped = list(await client.rpc('regional_centros'));
      final assurance = await client.rpc('regional_aal2') == true;
      Map<String,dynamic>? metrics;
      List<Map<String,dynamic>> people = [], queue = [], notices = [], history = [];
      if (role == 'Coordinador') {
        final now = DateTime.now();
        metrics = Map<String,dynamic>.from(await client.rpc('regional_dashboard', params: {
          'p_municipio': municipality, 'p_centro': center,
          'p_desde': dateText(now.subtract(Duration(days: days - 1))), 'p_hasta': dateText(now),
        }) as Map);
        queue = list(await client.rpc('regional_bandeja'));
        notices = list(await client.rpc('regional_alertas_lista'));
      } else if (role == 'Responsable de sede') {
        queue = list(await client.rpc('regional_bandeja'));
      } else if (assurance) {
        people = list(await client.rpc('regional_cuentas'));
      }
      if (assurance) history = list(await client.rpc('regional_auditoria_lista'));
      if (!mounted || g != generation || store.currentUser.id != account || !store.signedIn) return;
      setState(() {
        centers = scoped; dashboard = metrics; rows = metrics == null ? [] : list(metrics['sedes']);
        accounts = people; requests = queue; alerts = notices; audit = history; aal2 = assurance; busy = false;
      });
    } catch (_) {
      if (mounted && g == generation) setState(() { busy = false; error = 'No se pudo verificar el acceso o consultar el backend. Comprueba la migración, la sesión y la conexión de staging.'; });
    }
  }

  Future<void> _mfa() async {
    try {
      await verifyRegionalTotp(context, client);
      if (mounted) await refresh();
    } catch (_) {
      if (mounted) setState(() => error = 'No fue posible verificar el autenticador. Reintenta o consulta el procedimiento de recuperación.');
    }
  }

  Future<void> action(String rpc, Map<String,dynamic> params) async {
    if (busy || aal2 != true) return;
    if (demo) { try { RegionalDemo.of(store).perform(rpc,params); await refresh(); } catch (_) { setState(()=>error="Operación demo rechazada."); } return; }
    setState(() => busy = true);
    try {
      await client.rpc(rpc, params: params);
      if (!mounted) return;
      await refresh();
    } catch (_) {
      if (mounted) setState(() { busy = false; error = 'Operación rechazada. Verifica permisos, MFA y estado vigente.'; });
    }
  }

  Future<String?> reason(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(title), content: TextField(controller: controller, maxLength: 250, maxLines: 3, decoration: const InputDecoration(labelText: 'Motivo operativo (sin datos personales)')),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
        FilledButton(onPressed: () { final value = controller.text.trim(); if (value.length >= 3) Navigator.pop(dialog,value); }, child: const Text('Confirmar'))]));
    controller.dispose();
    return result;
  }

  Future<void> export() async {
    if (identity || busy) return;
    try {
      final now = DateTime.now();
      final data = demo ? RegionalDemo.of(store).metrics(municipality,center,days) : Map<String,dynamic>.from(await client.rpc('regional_dashboard', params: {
        'p_municipio': municipality, 'p_centro': center, 'p_desde': dateText(now.subtract(Duration(days: days-1))), 'p_hasta': dateText(now),
      }) as Map);
      final csv = StringBuffer('sede,municipio,dosis_registradas,stock_no_vencido,solicitudes_pendientes,desde,hasta,corte,fuente\r\n');
      for (final row in list(data['sedes'])) {
        csv.writeln([row['nombre'],row['municipio'],row['dosis_registradas'],row['stock_no_vencido'],row['solicitudes_pendientes'],data['desde'],data['hasta'],data['corte'],data['fuente']].map(csvCell).join(','));
      }
      if (!mounted || !store.signedIn || (!demo && store.currentUser.role != 'Coordinador')) return;
      final ok = await descargarArchivo(demo ? 'vacunaplus-DEMO.csv' : 'vacunaplus-agregados.csv',Uint8List.fromList(utf8.encode(csv.toString())),'text/csv;charset=utf-8');
      if (mounted && !ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exportación disponible en web.')));
    } catch (_) { if (mounted) setState(() => error = 'Exportación no autorizada o no disponible.'); }
  }

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    if (!s.signedIn || !s.currentUser.active || !['Administrador','Coordinador','Responsable de sede'].contains(s.currentUser.role)) {
      return Scaffold(body: Center(child: TextButton(onPressed: () => Navigator.pushNamedAndRemoveUntil(context,'/',(_) => false),child: const Text('Acceso restringido. Iniciar sesión'))));
    }
    final selected = tab < labels.length ? tab : 0;
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1000;
      final medium = constraints.maxWidth >= 720 && constraints.maxHeight >= 650;

      return Scaffold(
        backgroundColor: context.vp.background,
        appBar: AppBar(backgroundColor: context.vp.brand, foregroundColor: context.vp.onBrand, elevation: 0, title: Text(wide ? 'VacunaPlus  |  Coordinación regional' : 'VacunaPlus', style: TextStyle(color: context.vp.onBrand, fontWeight: FontWeight.w700, fontSize: 20)), actions: [
          IconButton(
            tooltip: s.darkMode ? 'Activar modo claro' : 'Activar modo oscuro',
            onPressed: s.toggleDarkMode,
            icon: Icon(s.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
          IconButton(tooltip: 'Actualizar datos',onPressed: busy ? null : refresh,icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'Cerrar sesión', onPressed: () async { await s.signOut(); if (context.mounted) Navigator.pushNamedAndRemoveUntil(context,'/',(_) => false); }, icon: const Icon(Icons.logout)),
        ]),
        drawer: medium ? null : Drawer(backgroundColor: context.vp.brand, child: SafeArea(child: _sidebar(selected, true, closeDrawer: true))),
        body: Row(children: [
          if (medium) SizedBox(width: wide ? 248 : 80, child: _sidebar(selected, wide)),
          Expanded(child: SelectionArea(child: SingleChildScrollView(padding: EdgeInsets.all(medium ? 28 : 16),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
            Text(labels[selected] == 'Resumen' && !identity ? 'Supervisión de La Paz y El Alto' : labels[selected],style: context.vpText.headlineSmall),
            const SizedBox(height: 5),
            Text('${s.currentUser.name} · ${demo ? 'Demostración local' : s.currentUser.role}'),
            const SizedBox(height: 16),
            if (demo) Card(color: context.vp.warning.container, elevation: 0, child: Padding(padding: const EdgeInsets.all(16),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [Text('MODO DEMOSTRACIÓN · Datos sintéticos; cambios locales durante esta ejecución.', style: TextStyle(color: context.vp.warning.onContainer)), TextButton(onPressed: () => setState(() {previewIdentity = !previewIdentity; tab=0;}),child: Text(identity ? 'Ver coordinación (demo)' : 'Ver identidades (demo)'))]))),
            if (!demo && const ['localhost', '127.0.0.1', '10.0.2.2']
                .contains(Uri.tryParse(VacunaSupabase.url)?.host))
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Supabase local · datos sintéticos de prueba'),
              ),
            if (siteManager) Wrap(children: [
              TextButton(onPressed: () => Navigator.pushNamed(context, '/agenda'), child: const Text('Agenda y llegadas')),
              TextButton(onPressed: () => Navigator.pushNamed(context, '/vaccination'), child: const Text('Registro sanitario')),
              TextButton(onPressed: () => Navigator.pushNamed(context, '/inventory'), child: const Text('Inventario de sede')),
            ]),
            if (!demo && aal2 == false) Card(child: Padding(padding: const EdgeInsets.all(16),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [const Text('Sesión AAL1: operaciones sensibles bloqueadas.'), TextButton(onPressed: busy ? null : _mfa,child: const Text('Verificar autenticador TOTP'))]))),
            if (busy) const LinearProgressIndicator(),
            if (error != null) Card(child: Padding(padding: const EdgeInsets.all(16),child: Text(error!))),
            const SizedBox(height: 18),
            if (!busy && error == null) _page(labels[selected]),
          ])))),
        ]),
      );
    });
  }

  Widget _sidebar(int selected, bool expanded, {bool closeDrawer = false}) => Container(
    color: context.vp.brand,
    child: ListView(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20), children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12), child: Row(children: [
        Icon(Icons.health_and_safety, color: context.vp.onBrand, size: 34),
        if (expanded) Expanded(child: Padding(padding: EdgeInsets.only(left: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('VacunaPlus', style: TextStyle(color: context.vp.onBrand, fontSize: 20, fontWeight: FontWeight.bold)), Text('PLATAFORMA REGIONAL', style: TextStyle(color: context.vp.onBrand, fontSize: 10, letterSpacing: 0.6))])))
      ])),
      const SizedBox(height: 24),
      for (int i = 0; i < labels.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: selected == i ? context.vp.onBrand.withValues(alpha: .18) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            child: Semantics(
              button: true,
              selected: selected == i,
              label: labels[i],
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () {
                  setState(() => tab = i);
                  if (closeDrawer) Navigator.pop(context);
                },
                child: ExcludeSemantics(
                  child: Tooltip(
                    message: labels[i],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      child: Row(children: [
                        Icon(icons[i], color: context.vp.onBrand, size: 23),
                        if (expanded)
                          Expanded(child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(labels[i], style: TextStyle(
                              color: context.vp.onBrand,
                              fontWeight: selected == i ? FontWeight.w700 : FontWeight.w400,
                            )),
                          )),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (expanded) Padding(padding: const EdgeInsets.all(14), child: Text('LA PAZ · EL ALTO', style: TextStyle(color: context.vp.onBrand, fontSize: 11, letterSpacing: 1)))
    ]),
  );

  Widget _page(String label) {
    switch(label) {
      case 'Resumen': return identity ? _identitySummary() : _dashboard();
      case 'Establecimientos': return _records(centers, (r) => '${r['nombre']} · ${r['municipio'] ?? 'Municipio sin verificar'}', (r) => 'ID ${r['id']} • Código: ${r['codigo_oficial'] ?? 'Pendiente'}\n${r['horario']} • ${r['verificado']==true ? 'Verificado' : 'Pendiente de verificación'}', (r)=>TextButton(onPressed: aal2==true && !identity ? ()=>_editCenter(r) : null,child:const Text('Editar directorio')));
      case 'Cuentas': return Column(crossAxisAlignment: CrossAxisAlignment.start,children: [FilledButton.icon(onPressed: aal2==true ? _invite : null, icon: const Icon(Icons.person_add),label: const Text('Invitar personal')),const SizedBox(height:12),_records(accounts,(r) => '${r['nombre']} · ${r['rol']}',(r) => '${r['centro']} • ${r['activo']==true ? 'Activa' : r['pendiente']==true ? 'Invitación pendiente' : 'Inactiva'}', (r) => demo && r['pendiente']==true ? TextButton(onPressed:()=>_activateDemo(r),child:const Text('Simular aceptación del titular')) : r['activo']==true ? Wrap(children:[TextButton(onPressed:aal2!=true?null:()=>action('regional_asignar_rol',{'p_id':r['id'],'p_rol':r['rol']=='Personal de salud'?'Responsable de sede':'Personal de salud'}),child:const Text('Cambiar rol de sede')),TextButton(onPressed: aal2!=true ? null : () async { final m=await reason('Desactivar cuenta'); if(m!=null) await action('regional_desactivar',{'p_id':r['id'],'p_motivo':m}); },child: const Text('Desactivar'))]) : null)]);
      case 'Reposición': return siteManager ? Column(children:[FilledButton(onPressed:aal2==true?_requestStock:null,child:const Text('Solicitar reposición')),_records(requests,(r)=>'${r['vacuna']} · ${r['centro']}',(r)=>'${r['cantidad']} dosis · ${r['estado']}',(r)=>['Despachada','Parcial'].contains(r['estado'])?TextButton(onPressed:aal2==true?()=>_receive(r):null,child:const Text('Confirmar recepción física')):null)]) : _records(requests,(r) => '${r['vacuna']} · ${r['centro']}',(r) => '${r['cantidad']} dosis • ${r['estado']} • Solicitud ${r['id']}',(r) => r['estado']=='Aprobada' ? TextButton(onPressed: aal2==true ? ()=>_dispatch(r) : null,child:const Text('Registrar despacho')) : r['estado']!='Pendiente' ? null : Wrap(children: [TextButton(onPressed: aal2!=true ? null : () => _decide(r,true),child: const Text('Aprobar')),TextButton(onPressed: aal2!=true ? null : () => _decide(r,false),child: const Text('Rechazar'))]));
      case 'Alertas': return Column(children:[FilledButton(onPressed:aal2==true?()=>action('regional_generar_alertas',{}):null,child:const Text('Comprobar alertas')),_records(alerts,(r) => '${r['tipo']} · ${r['centro']}',(r) => '${r['estado']}',(r) => r['estado']=='Resuelta' ? null : TextButton(onPressed: aal2!=true ? null : () => action('regional_alerta_estado',{'p_id':r['id'],'p_estado':r['estado']=='Abierta' ? 'Reconocida' : 'Resuelta'}),child: Text(r['estado']=='Abierta' ? 'Reconocer' : 'Resolver')))]);
      case 'Reportes': return Column(crossAxisAlignment: CrossAxisAlignment.start,children:[_dashboard(),const SizedBox(height:12),FilledButton.icon(onPressed: dashboard==null ? null : export,icon: const Icon(Icons.download),label: const Text('Exportar CSV agregado'))]);
      case 'Predicción': return demo
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextButton(onPressed: () => Navigator.pushNamed(context, '/predictive-analysis'),
              child: const Text('Abrir motor predictivo')),
            _records(SimulatedPrediction.days.map((d)=><String,dynamic>{'dia':d.name,'personas':d.people}).toList(),(r)=>'${r['dia']} · simulación',(r)=>'${r['personas']} personas (dato ilustrativo)'),
          ])
        : Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Sin pronósticos aprobados disponibles por sede.'),
              TextButton(onPressed: () => Navigator.pushNamed(context, '/predictive-analysis'),
                child: const Text('Abrir motor predictivo')),
            ],
          )));
      default: return _records(audit,(r) => '${r['accion']} • ${r['resultado']}',(r) => '${r['fecha']}\nEntidad: ${r['entidad']}\nCorrelación: ${r['correlacion']}');
    }
  }

  Future<void> _requestStock() async {
    final selectedSite = await _pick(centers, 'Seleccionar sede', 'nombre');
    if (selectedSite == null || !mounted) return;
    try {
      final products = list(await client.rpc('regional_productos_reposicion', params: {'p_centro': selectedSite}));
      if (!mounted) return;
      final selectedProduct = await _pick(products, 'Seleccionar producto y presentación', 'nombre');
      if (selectedProduct == null || !mounted) return;
      final data = await _stockInput('Solicitar reposición', ['Cantidad de dosis', 'Referencia de solicitud']);
      final quantity = int.tryParse(data?['Cantidad de dosis'] ?? '');
      if (data == null || quantity == null || quantity <= 0 || !mounted) return;
      await action('sal_reposicion_referencia', {
        'p_accion': 'solicitar', 'p_referencia': data['Referencia de solicitud'],
        'p_datos': {'centro_id': selectedSite, 'producto_id': selectedProduct, 'cantidad': quantity},
      });
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo preparar la solicitud.');
    }
  }

  Future<int?> _pick(List<Map<String,dynamic>> rows, String title, String label) {
    if (rows.isEmpty) {
      setState(() => error = 'Sin opciones autorizadas para esta operación.');
      return Future.value();
    }
    return showDialog<int>(context: context, builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: rows.map((row) => SimpleDialogOption(
        onPressed: () => Navigator.pop(ctx, row['id'] as int),
        child: Text('${row[label]}'),
      )).toList(),
    ));
  }

  Future<Map<String,String>?> _stockInput(String title, List<String> labels) async {
    final controllers = {for (final label in labels) label: TextEditingController()};
    try {
      return await showDialog<Map<String,String>>(context: context, builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final entry in controllers.entries) TextField(
            decoration: InputDecoration(labelText: entry.key),
            controller: entry.value,
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controllers.map(
            (label, controller) => MapEntry(label, controller.text.trim()))), child: const Text('Confirmar')),
        ],
      ));
    } finally {
      for (final controller in controllers.values) {
        controller.dispose();
      }
    }
  }

  Future<void> _dispatch(Map<String,dynamic> row) async {
    if (demo) {
      await action('regional_despachar', {'p_id': row['id']});
      return;
    }
    final data = await _stockInput('Registrar despacho externo', ['Cantidad de dosis', 'Referencia externa']);
    final quantity = int.tryParse(data?['Cantidad de dosis'] ?? '');
    if (data == null || quantity == null || quantity <= 0 || !mounted) return;
    await action('sal_reposicion', {
      'p_accion': 'despachar', 'p_id': row['id'],
      'p_datos': {'cantidad': quantity, 'referencia_externa': data['Referencia externa']},
    });
  }

  Future<void> _receive(Map<String,dynamic> row) async {
    try {
      final lots = list(await client.rpc('regional_lotes_recepcion', params: {'p_id': row['id']}));
      if (!mounted) return;
      final lot = await _pick(lots, 'Confirma el lote físicamente recibido', 'codigo');
      if (lot == null || !mounted) return;
      final data = await _stockInput('Registrar recepción', [
        'Referencia de recepción', 'Aceptadas', 'Retenidas', 'Rechazadas', 'Motivo de diferencia',
      ]);
      if (data == null || !mounted) return;
      await action('sal_reposicion_referencia', {
        'p_accion': 'recibir', 'p_solicitud': row['id'],
        'p_referencia': data['Referencia de recepción'],
        'p_datos': {
          'lote_id': lot,
          'aceptadas': int.tryParse(data['Aceptadas']!),
          'retenidas': int.tryParse(data['Retenidas']!),
          'rechazadas': int.tryParse(data['Rechazadas']!),
          'motivo': data['Motivo de diferencia'],
        },
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Recepción no disponible.');
    }
  }

  Future<void> _activateDemo(Map<String,dynamic> r) async {
    final pw=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Simulación: titular define su contraseña'),content:TextField(controller:pw,obscureText:true,decoration:const InputDecoration(labelText:'Clave ficticia, mínimo 12 caracteres')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Aceptar'))]));
    final value=pw.text;pw.dispose();if(ok!=true||!mounted)return;
    try{RegionalDemo.of(store).activate(r['id'] as String,value);await refresh();}catch(_){if(mounted)setState(()=>error='Usa una clave ficticia de al menos 12 caracteres.');}
  }
  Future<void> _invite() async {
    final name=TextEditingController(), email=TextEditingController();
    int? selected=centers.isEmpty?null:centers.first['id'] as int;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>AlertDialog(title:const Text('Invitar personal'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Nombre')),TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:InputDecoration(labelText:demo?'Correo ficticio @example.com':'Correo')),DropdownButton<int>(isExpanded:true,value:selected,items:centers.map((r)=>DropdownMenuItem(value:r['id'] as int,child:Text('${r['nombre']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>update(()=>selected=v))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Invitar'))])));
    final n=name.text.trim(), e=email.text.trim().toLowerCase(); name.dispose();email.dispose();
    if(ok!=true||selected==null||!mounted)return;
    if(n.length<2||!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)){setState(()=>error='Nombre o correo inválido.');return;}
    try { if(demo){RegionalDemo.of(store).invite(e,n,selected!);}else{final result=await client.functions.invoke('regional-invite',body:{'email':e,'nombre':n,'centro_id':selected});if(result.status!=200)throw StateError('Invitación rechazada');} if(mounted)await refresh(); }catch(_){if(mounted)setState(()=>error='Invitación rechazada o pendiente de reconciliación.');}
  }
  Future<void> _editCenter(Map<String,dynamic> r) async {
    final hours=TextEditingController(text:r['horario'] as String?), code=TextEditingController(text:r['codigo_oficial'] as String?);
    String municipality=r['municipio']=='El Alto'?'El Alto':'La Paz';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>AlertDialog(title:Text('Editar ${r['nombre']}'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:hours,decoration:const InputDecoration(labelText:'Horario')),TextField(controller:code,decoration:const InputDecoration(labelText:'Código oficial')),DropdownButton<String>(value:municipality,items:['La Paz','El Alto'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>update(()=>municipality=v!))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Guardar'))])));
    final h=hours.text.trim(), co=code.text.trim();hours.dispose();code.dispose();if(ok==true&&mounted)await action('regional_editar_centro',{'p_id':r['id'],'p_horario':h,'p_codigo':co,'p_municipio':r['municipio'] ?? municipality});
  }

  Future<void> _decide(Map<String,dynamic> r,bool approve) async {
    final m = await reason(approve ? 'Aprobar reposición' : 'Rechazar reposición');
    if (m == null || !mounted) return;
    if (demo) {
      await action('regional_decidir', {'p_id':r['id'], 'p_aprobar':approve, 'p_motivo':m});
      return;
    }
    final data = approve ? await _stockInput('Cantidad aprobada', ['Cantidad de dosis']) : null;
    final quantity = approve ? int.tryParse(data?['Cantidad de dosis'] ?? '') : 0;
    if (quantity == null || !mounted) return;
    await action('sal_reposicion', {
      'p_accion': 'aprobar', 'p_id': r['id'],
      'p_datos': {'cantidad': quantity, 'motivo': m},
    });
  }

  Widget _identitySummary() => const Card(child: Padding(padding: EdgeInsets.all(20),child: Text('Administración de identidades • Las cuentas se limitan a las sedes asignadas. No existe acceso clínico automático. Invitación por correo; el titular define su contraseña. Las operaciones reales exigen MFA.')));

  Widget _dashboard() {
    final available = dashboard != null && rows.isNotEmpty;
    final scoped = centers.where((c) => municipality==null || c['municipio']==municipality).toList();
    int total(String key) => rows.fold<int>(0,(sum,r) => sum + (r[key] as num).toInt());
    return Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Wrap(spacing:12,runSpacing:12,children:[
        SizedBox(width: 220,child: DropdownButtonFormField<String>(initialValue: municipality ?? 'Todos',decoration: const InputDecoration(labelText:'Municipio'),items: ['Todos','La Paz','El Alto'].map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),onChanged:(v){setState((){municipality=v=='Todos'?null:v;center=null;});refresh();})),
        SizedBox(width: 250,child: DropdownButtonFormField<int>(key: ValueKey('$municipality-$center'),initialValue: scoped.any((c)=>c['id']==center)?center:0,isExpanded:true,decoration:const InputDecoration(labelText:'Establecimiento'),items:[const DropdownMenuItem(value:0,child:Text('Todas las sedes')),...scoped.map((c)=>DropdownMenuItem(value:c['id'] as int,child:Text('${c['nombre']}',overflow:TextOverflow.ellipsis)))],onChanged:(v){setState(()=>center=v==0?null:v);refresh();})),
        SizedBox(width: 190,child: DropdownButtonFormField<int>(initialValue:days,decoration:const InputDecoration(labelText:'Periodo'),items:[7,30,90,365].map((d)=>DropdownMenuItem(value:d,child:Text('Últimos $d días'))).toList(),onChanged:(v){if(v!=null){setState(()=>days=v);refresh();}})),
      ]), const SizedBox(height:18),
      LayoutBuilder(builder: (context, c) { final count = c.maxWidth >= 850 ? 3 : c.maxWidth >= 520 ? 2 : 1; final width = (c.maxWidth - (count - 1)*12 - 1)/count; return Wrap(spacing:12,runSpacing:12,children:[
        _metric('Dosis registradas',available?'${total('dosis_registradas')}':'—','Aplicaciones, no personas únicas',Icons.vaccines_outlined,width,context.vp.success.icon),
        _metric('Stock no vencido',available?'${total('stock_no_vencido')}':'—','No equivale a stock utilizable',Icons.inventory_2_outlined,width,context.vp.info.icon),
        _metric('Reposiciones pendientes',available?'${total('solicitudes_pendientes')}':'—','Solicitudes en estado Pendiente',Icons.local_shipping_outlined,width,context.vp.warning.icon),
        _metric('Sedes verificadas',available?'${rows.length}':'—','Con alcance vigente y filtro',Icons.local_hospital_outlined,width,context.vp.brand),
        _metric('Citas / llegadas',available?'${total('citas')} / ${total('llegadas')}':'—',demo?'Turnos de demostración':'Registros en el periodo y sede',Icons.calendar_month_outlined,width,context.vp.chartSecondary),
        _metric('No vacunados / cobertura', !demo && available ? total('no_vacunados').toString()+' / —' : '—','Sin denominador validado',Icons.analytics_outlined,width,context.vp.textMuted),
      ]); }),const SizedBox(height:18),
      Text('Comparación por establecimiento',style:Theme.of(context).textTheme.titleMedium),
      Text(dashboard==null?'Fuente: sin consulta verificada.':'Fuente: ${dashboard!['fuente']} · Corte: ${dashboard!['corte']}'),
      const SizedBox(height: 12),
      if (available) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: context.vp.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.vp.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Dosis registradas por municipio', style: context.vpText.titleMedium),
        const SizedBox(height: 12),
        for (final name in ['La Paz', 'El Alto']) if (municipality == null || municipality == name) ...[
          if (rows.any((r) => r['municipio'] == name)) ...[
            Text('$name · ${rows.where((r) => r['municipio'] == name).fold<int>(0, (sum, r) => sum + (r['dosis_registradas'] as num).toInt())} dosis'),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: total('dosis_registradas') > 0 ? (rows.where((r) => r['municipio'] == name).fold<int>(0, (sum, r) => sum + (r['dosis_registradas'] as num).toInt()) / total('dosis_registradas')).clamp(0.0, 1.0).toDouble() : 0.0, minHeight: 9, borderRadius: BorderRadius.circular(8), color: name == 'La Paz' ? context.vp.brand : context.vp.info.icon, backgroundColor: context.vp.chartTrack),
          ] else Text('$name · Sin registros para el filtro'),
          const SizedBox(height: 14),
        ],
        Text('Proporción del total filtrado; no representa cobertura poblacional.', style: context.vpText.bodySmall),
      ])),
      _records(rows,(r)=>'${r['nombre']} · ${r['municipio']}',(r)=>'Dosis: ${r['dosis_registradas']} · Stock no vencido: ${r['stock_no_vencido']} · Pendientes: ${r['solicitudes_pendientes']}'),
    ]);
  }
  Widget _metric(String title,String value,String detail,IconData icon,double width,Color accent) => SizedBox(width:width,child: Container(
    constraints: const BoxConstraints(minHeight: 174),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: context.vp.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.vp.border), boxShadow: const [BoxShadow(color: Color(0x090F392B), blurRadius: 12, offset: Offset(0,4))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
      Row(children:[Container(padding: const EdgeInsets.all(9),decoration: BoxDecoration(color: accent.withValues(alpha:0.10),borderRadius: BorderRadius.circular(9)),child: Icon(icon,color:accent,size:23)),const Spacer(),Container(width:8,height:8,decoration:BoxDecoration(color:accent,shape:BoxShape.circle))]),
      const SizedBox(height:12),Text(title,style:context.vpText.labelLarge),
      Text(value,style:TextStyle(fontSize:32,fontWeight:FontWeight.w800,color:accent)),
      Text(detail,style:context.vpText.bodySmall)
    ])));
  Widget _records(List<Map<String,dynamic>> data,String Function(Map<String,dynamic>) title,String Function(Map<String,dynamic>) detail,[Widget? Function(Map<String,dynamic>)? controls]) => data.isEmpty ? const Padding(padding:EdgeInsets.symmetric(vertical:20),child:Text('Sin registros disponibles para este alcance o filtro.')) : Column(children:data.map((r)=>Card(color: context.vp.surface, elevation: 0, margin: const EdgeInsets.only(top: 8,bottom: 4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),side: const BorderSide(color:Color(0xFFDCE6DF))), child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(title(r),style:const TextStyle(fontWeight:FontWeight.bold)),Text(detail(r)),if(controls!=null) controls(r)??const SizedBox.shrink()])))).toList());
}

/// Neutraliza fórmulas, incluidas las precedidas por espacios o controles.
String csvCell(Object? value) {
  var text = value?.toString() ?? '';
  if (RegExp(r'^[\s\u0000-\u001f]*[=+@-]').hasMatch(text) || RegExp(r'^[\t\r\n]').hasMatch(text)) text = "'$text";
  return '"${text.replaceAll('"','""')}"';
}

class _TotpDialog extends StatefulWidget {
  const _TotpDialog({this.secret});
  final String? secret;
  @override
  State<_TotpDialog> createState() => _TotpDialogState();
}
class _TotpDialogState extends State<_TotpDialog> {
  final code = TextEditingController();
  @override
  void dispose() { code.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verificación TOTP'),
    content: Column(mainAxisSize:MainAxisSize.min,children:[if(widget.secret!=null)...[const Text('Agrega manualmente esta clave a tu autenticador. No la compartas.'),SelectableText(widget.secret!)],TextField(controller: code, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, autofocus: true, decoration: const InputDecoration(labelText:'Código del autenticador'))]),
    actions: [TextButton(onPressed: () => Navigator.pop(context),child: const Text('Cancelar')),FilledButton(onPressed: () { if(RegExp(r'^\d{6}$').hasMatch(code.text)) Navigator.pop(context,code.text); },child: const Text('Verificar'))],
  );
}

/// Usa el mismo desafío TOTP en coordinación y en el inventario de sede.
Future<void> verifyRegionalTotp(BuildContext context, SupabaseClient client) async {
  final factors = await client.auth.mfa.listFactors();
  if (!context.mounted) return;
  final verified = factors.totp.where((factor) => factor.status.name == 'verified');
  if (verified.isNotEmpty) {
    final code = await showDialog<String>(context: context, builder: (_) => const _TotpDialog());
    if (code != null) await client.auth.mfa.challengeAndVerify(factorId: verified.first.id, code: code);
    return;
  }
  final enrolled = await client.auth.mfa.enroll(factorType: FactorType.totp, friendlyName: 'VacunaPlus');
  if (!context.mounted) return;
  final secret = enrolled.totp?.secret;
  if (secret == null) throw StateError('Factor no disponible');
  final code = await showDialog<String>(context: context, builder: (_) => _TotpDialog(secret: secret));
  if (code == null) {
    await client.auth.mfa.unenroll(enrolled.id);
  } else {
    await client.auth.mfa.challengeAndVerify(factorId: enrolled.id, code: code);
  }
}
