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
  List<Map<String, dynamic>> centers = [], rows = [], accounts = [], requests = [], alerts = [], audit = [], predictions = [];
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
    setState(() { busy = !demo; error = null; dashboard = null; rows = []; centers = []; accounts = []; requests = []; alerts = []; audit = []; predictions = []; aal2 = null; });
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
      List<Map<String,dynamic>> people = [], queue = [], notices = [], history = [], forecasts = [];
      if (role == 'Coordinador') {
        final now = DateTime.now();
        metrics = Map<String,dynamic>.from(await client.rpc('regional_dashboard', params: {
          'p_municipio': municipality, 'p_centro': center,
          'p_desde': dateText(now.subtract(Duration(days: days - 1))), 'p_hasta': dateText(now),
        }) as Map);
        queue = list(await client.rpc('regional_bandeja'));
        notices = list(await client.rpc('regional_alertas_lista'));
        forecasts = list(await client.rpc('regional_pronosticos_lista'));
      } else if (role == 'Responsable de sede') {
        queue = list(await client.rpc('regional_bandeja'));
      } else if (assurance) {
        people = list(await client.rpc('regional_cuentas'));
      }
      if (assurance) history = list(await client.rpc('regional_auditoria_lista'));
      if (!mounted || g != generation || store.currentUser.id != account || !store.signedIn) return;
      setState(() {
        centers = scoped; dashboard = metrics; rows = metrics == null ? [] : list(metrics['sedes']);
        accounts = people; requests = queue; alerts = notices; audit = history; predictions=forecasts; aal2 = assurance; busy = false;
      });
    } catch (_) {
      if (mounted && g == generation) setState(() { busy = false; error = 'No se pudo verificar el acceso o consultar el backend. Comprueba la migración, la sesión y la conexión de staging.'; });
    }
  }

  Future<void> _mfa() async {
    try {
      final factors = await client.auth.mfa.listFactors();
      if (!mounted) return;
      if (factors.totp.where((f)=>f.status.name=='verified').isEmpty) {
        final enrolled = await client.auth.mfa.enroll(factorType: FactorType.totp, friendlyName: 'VacunaPlus');
        if (!mounted) return;
        final secret = enrolled.totp?.secret;
        if (secret == null) throw StateError('Factor no disponible');
        final code = await showDialog<String>(context:context,builder:(_)=>_TotpDialog(secret:secret));
        if (code == null) { await client.auth.mfa.unenroll(enrolled.id); return; }
        await client.auth.mfa.challengeAndVerify(factorId:enrolled.id,code:code);
        if(mounted)await refresh();
        return;
      }
      final factor = factors.totp.firstWhere((f)=>f.status.name=='verified');
      final code = await showDialog<String>(context: context, builder: (_) => const _TotpDialog());
      if (code == null || !mounted) return;
      await client.auth.mfa.challengeAndVerify(factorId: factor.id, code: code);
      if (mounted) await refresh();
    } catch (_) { if (mounted) setState(() => error = 'No fue posible verificar el autenticador. Reintenta o consulta el procedimiento de recuperación.'); }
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
        backgroundColor: const Color(0xFFF3F6F5),
        appBar: AppBar(backgroundColor: const Color(0xFF103D30), foregroundColor: Colors.white, elevation: 0, title: Text(wide ? 'VacunaPlus  |  Coordinación regional' : 'VacunaPlus', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20)), actions: [
          IconButton(tooltip: 'Actualizar datos',onPressed: busy ? null : refresh,icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'Cerrar sesión', onPressed: () async { await s.signOut(); if (context.mounted) Navigator.pushNamedAndRemoveUntil(context,'/',(_) => false); }, icon: const Icon(Icons.logout)),
        ]),
        drawer: medium ? null : Drawer(backgroundColor: const Color(0xFF103D30), child: SafeArea(child: _sidebar(selected, true, closeDrawer: true))),
        body: Row(children: [
          if (medium) SizedBox(width: wide ? 248 : 80, child: _sidebar(selected, wide)),
          Expanded(child: SelectionArea(child: SingleChildScrollView(padding: EdgeInsets.all(medium ? 28 : 16),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
            Text(labels[selected] == 'Resumen' && !identity ? 'Supervisión de La Paz y El Alto' : labels[selected],style: const TextStyle(fontSize: 27,fontWeight: FontWeight.w800,color: Color(0xFF103D30))),
            const SizedBox(height: 5),
            Text('${s.currentUser.name} · ${demo ? 'Demostración local' : s.currentUser.role}'),
            const SizedBox(height: 16),
            if (demo) Card(color: const Color(0xFFFFF4D9), elevation: 0, child: Padding(padding: const EdgeInsets.all(16),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [const Text('MODO DEMOSTRACIÓN · Datos sintéticos; cambios locales durante esta ejecución.'), TextButton(onPressed: () => setState(() {previewIdentity = !previewIdentity; tab=0;}),child: Text(identity ? 'Ver coordinación (demo)' : 'Ver identidades (demo)'))]))),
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
    color: const Color(0xFF103D30),
    child: ListView(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20), children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12), child: Row(children: [
        const Icon(Icons.health_and_safety, color: Color(0xFFA7F3D0), size: 34),
        if (expanded) const Expanded(child: Padding(padding: EdgeInsets.only(left: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('VacunaPlus', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)), Text('PLATAFORMA REGIONAL', style: TextStyle(color: Color(0xFFB7D9C5), fontSize: 10, letterSpacing: 0.6))])))
      ])),
      const SizedBox(height: 24),
      for (int i = 0; i < labels.length; i++) Padding(padding: const EdgeInsets.only(bottom: 6), child: Material(
        color: selected == i ? const Color(0xFF267C57) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(borderRadius: BorderRadius.circular(9), onTap: () {setState(() => tab = i); if (closeDrawer) Navigator.pop(context);},
          child: Tooltip(message: labels[i], child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), child: Row(children: [Icon(icons[i], color: Colors.white, size: 23), if (expanded) Expanded(child: Padding(padding: const EdgeInsets.only(left: 12), child: Text(labels[i], style: TextStyle(color: Colors.white, fontWeight: selected == i ? FontWeight.w700 : FontWeight.w400))))])))),
      )),
      if (expanded) const Padding(padding: EdgeInsets.all(14), child: Text('LA PAZ · EL ALTO', style: TextStyle(color: Color(0xFFB7D9C5), fontSize: 11, letterSpacing: 1)))
    ]),
  );

  Widget _page(String label) {
    switch(label) {
      case 'Resumen': return identity ? _identitySummary() : _dashboard();
      case 'Establecimientos': return _records(centers, (r) => '${r['nombre']} · ${r['municipio'] ?? 'Municipio sin verificar'}', (r) => 'ID ${r['id']} • Código: ${r['codigo_oficial'] ?? 'Pendiente'}\n${r['horario']} • ${r['verificado']==true ? 'Verificado' : 'Pendiente de verificación'}', (r)=>TextButton(onPressed: aal2==true && !identity ? ()=>_editCenter(r) : null,child:const Text('Editar directorio')));
      case 'Cuentas': return Column(crossAxisAlignment: CrossAxisAlignment.start,children: [FilledButton.icon(onPressed: aal2==true ? _invite : null, icon: const Icon(Icons.person_add),label: const Text('Invitar personal')),const SizedBox(height:12),_records(accounts,(r) => '${r['nombre']} · ${r['rol']}',(r) => '${r['centro']} • ${r['activo']==true ? 'Activa' : r['pendiente']==true ? 'Invitación pendiente' : 'Inactiva'}', (r) => demo && r['pendiente']==true ? TextButton(onPressed:()=>_activateDemo(r),child:const Text('Simular aceptación del titular')) : r['activo']==true ? Wrap(children:[TextButton(onPressed:aal2!=true?null:()=>action('regional_asignar_rol',{'p_id':r['id'],'p_rol':r['rol']=='Personal de salud'?'Responsable de sede':'Personal de salud'}),child:const Text('Cambiar rol de sede')),TextButton(onPressed: aal2!=true ? null : () async { final m=await reason('Desactivar cuenta'); if(m!=null) await action('regional_desactivar',{'p_id':r['id'],'p_motivo':m}); },child: const Text('Desactivar'))]) : null)]);
      case 'Reposición': return siteManager ? Column(children:[FilledButton(onPressed:aal2==true?_requestStock:null,child:const Text('Solicitar reposición')),_records(requests,(r)=>'${r['vacuna']} · ${r['centro']}',(r)=>'${r['cantidad']} dosis · ${r['estado']}',(r)=>r['estado']=='Despachada'?TextButton(onPressed:aal2==true?()=>_receive(r):null,child:const Text('Confirmar recepción física')):null)]) : _records(requests,(r) => '${r['vacuna']} · ${r['centro']}',(r) => '${r['cantidad']} dosis • ${r['estado']} • Solicitud ${r['id']}',(r) => r['estado']=='Aprobada' ? TextButton(onPressed: aal2==true ? ()=>action('regional_despachar',{'p_id':r['id']}) : null,child:const Text('Registrar despacho')) : r['estado']!='Pendiente' ? null : Wrap(children: [TextButton(onPressed: aal2!=true ? null : () => _decide(r,true),child: const Text('Aprobar')),TextButton(onPressed: aal2!=true ? null : () => _decide(r,false),child: const Text('Rechazar'))]));
      case 'Alertas': return Column(children:[FilledButton(onPressed:aal2==true?()=>action('regional_generar_alertas',{}):null,child:const Text('Comprobar alertas')),_records(alerts,(r) => '${r['tipo']} · ${r['centro']}',(r) => '${r['estado']}',(r) => r['estado']=='Resuelta' ? null : TextButton(onPressed: aal2!=true ? null : () => action('regional_alerta_estado',{'p_id':r['id'],'p_estado':r['estado']=='Abierta' ? 'Reconocida' : 'Resuelta'}),child: Text(r['estado']=='Abierta' ? 'Reconocer' : 'Resolver')))]);
      case 'Reportes': return Column(crossAxisAlignment: CrossAxisAlignment.start,children:[_dashboard(),const SizedBox(height:12),FilledButton.icon(onPressed: dashboard==null ? null : export,icon: const Icon(Icons.download),label: const Text('Exportar CSV agregado'))]);
      case 'Predicción': return demo ? _records(SimulatedPrediction.days.map((d)=><String,dynamic>{'dia':d.name,'personas':d.people}).toList(),(r)=>'${r['dia']} · simulación',(r)=>'${r['personas']} personas (dato ilustrativo)') : predictions.isEmpty ? const Card(child: Padding(padding: EdgeInsets.all(20),child: Text('Sin pronósticos publicados por el área ML. No se fabrican proyecciones.'))) : _records(predictions,(r)=>'${r['centro']} · ${r['indicador']}',(r)=>'Proyección: ${r['valor']} ${r['unidad']} · ${r['modelo']} ${r['version']}\nCorte: ${r['corte']} · Horizonte: ${r['horizonte_inicio']} a ${r['horizonte_fin']}\nIntervalo: ${r['limite_inferior'] ?? 'No disponible'} – ${r['limite_superior'] ?? 'No disponible'}');
      default: return _records(audit,(r) => '${r['accion']} • ${r['resultado']}',(r) => '${r['fecha']}\nEntidad: ${r['entidad']}\nCorrelación: ${r['correlacion']}');
    }
  }

  Future<void> _requestStock() async {
    try {
      final vaccines=list(await client.from('vacunas').select('id,nombre'));
      if(!mounted||centers.isEmpty||vaccines.isEmpty)return;
      int c=centers.first['id'] as int,v=vaccines.first['id'] as int; final amount=TextEditingController();
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const Text('Solicitar reposición'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButton<int>(isExpanded:true,value:c,items:centers.map((x)=>DropdownMenuItem(value:x['id'] as int,child:Text('${x['nombre']}'))).toList(),onChanged:(x)=>update(()=>c=x!)),DropdownButton<int>(isExpanded:true,value:v,items:vaccines.map((x)=>DropdownMenuItem(value:x['id'] as int,child:Text('${x['nombre']}'))).toList(),onChanged:(x)=>update(()=>v=x!)),TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Cantidad de dosis'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Enviar'))])));
      final n=int.tryParse(amount.text);amount.dispose();if(ok==true&&n!=null&&mounted)await action('regional_solicitar',{'p_centro':c,'p_vacuna':v,'p_cantidad':n});
    }catch(_){if(mounted)setState(()=>error='No se pudo preparar la solicitud.');}
  }
  Future<void> _receive(Map<String,dynamic> r) async {
    try {final lots=list(await client.rpc('regional_lotes_recepcion',params:{'p_id':r['id']}));if(!mounted)return;if(lots.isEmpty){setState(()=>error='No hay un lote vigente compatible. Coordina el registro físico del lote.');return;}
      final id=await showDialog<int>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Confirma el lote físicamente recibido'),children:lots.map((l)=>SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,l['id'] as int),child:Text('${l['codigo']} · vence ${l['vence']}'))).toList()));if(id!=null&&mounted)await action('regional_recibir',{'p_id':r['id'],'p_lote':id});
    }catch(_){if(mounted)setState(()=>error='Recepción no disponible.');}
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
    final h=hours.text.trim(), co=code.text.trim();hours.dispose();code.dispose();if(ok==true&&mounted)await action('regional_editar_centro',{'p_id':r['id'],'p_horario':h,'p_codigo':co,'p_municipio':municipality});
  }

  Future<void> _decide(Map<String,dynamic> r,bool approve) async {
    final m = await reason(approve ? 'Aprobar reposición' : 'Rechazar reposición');
    if (m != null) await action('regional_decidir',{'p_id':r['id'],'p_aprobar':approve,'p_motivo':m});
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
        _metric('Dosis registradas',available?'${total('dosis_registradas')}':'—','Aplicaciones, no personas únicas',Icons.vaccines_outlined,width,const Color(0xFF167446)),
        _metric('Stock no vencido',available?'${total('stock_no_vencido')}':'—','No equivale a stock utilizable',Icons.inventory_2_outlined,width,const Color(0xFF1565A6)),
        _metric('Reposiciones pendientes',available?'${total('solicitudes_pendientes')}':'—','Solicitudes en estado Pendiente',Icons.local_shipping_outlined,width,const Color(0xFF9B5700)),
        _metric('Sedes verificadas',available?'${rows.length}':'—','Con alcance vigente y filtro',Icons.local_hospital_outlined,width,const Color(0xFF087F82)),
        _metric('Citas / llegadas',demo&&available?'${total('citas')} / ${total('llegadas')}':'—',demo?'Turnos de demostración':'Contrato de turnos pendiente',Icons.calendar_month_outlined,width,const Color(0xFF6752A3)),
        _metric('No vacunados / cobertura','—','Sin denominador validado',Icons.analytics_outlined,width,const Color(0xFF526477)),
      ]); }),const SizedBox(height:18),
      Text('Comparación por establecimiento',style:Theme.of(context).textTheme.titleMedium),
      Text(dashboard==null?'Fuente: sin consulta verificada.':'Fuente: ${dashboard!['fuente']} · Corte: ${dashboard!['corte']}'),
      const SizedBox(height: 12),
      if (available) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFDCE6DF))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Dosis registradas por municipio', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Color(0xFF103D30))),
        const SizedBox(height: 12),
        for (final name in ['La Paz', 'El Alto']) if (municipality == null || municipality == name) ...[
          if (rows.any((r) => r['municipio'] == name)) ...[
            Text('$name · ${rows.where((r) => r['municipio'] == name).fold<int>(0, (sum, r) => sum + (r['dosis_registradas'] as num).toInt())} dosis'),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: total('dosis_registradas') > 0 ? (rows.where((r) => r['municipio'] == name).fold<int>(0, (sum, r) => sum + (r['dosis_registradas'] as num).toInt()) / total('dosis_registradas')).clamp(0.0, 1.0).toDouble() : 0.0, minHeight: 9, borderRadius: BorderRadius.circular(8), color: name == 'La Paz' ? const Color(0xFF267C57) : const Color(0xFF1565A6), backgroundColor: const Color(0xFFE7EEEA)),
          ] else Text('$name · Sin registros para el filtro'),
          const SizedBox(height: 14),
        ],
        const Text('Proporción del total filtrado; no representa cobertura poblacional.', style: TextStyle(fontSize: 12, color: Color(0xFF526477))),
      ])),
      _records(rows,(r)=>'${r['nombre']} · ${r['municipio']}',(r)=>'Dosis: ${r['dosis_registradas']} · Stock no vencido: ${r['stock_no_vencido']} · Pendientes: ${r['solicitudes_pendientes']}'),
    ]);
  }
  Widget _metric(String title,String value,String detail,IconData icon,double width,Color accent) => SizedBox(width:width,child: Container(
    constraints: const BoxConstraints(minHeight: 174),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFDCE6DF)), boxShadow: const [BoxShadow(color: Color(0x090F392B), blurRadius: 12, offset: Offset(0,4))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
      Row(children:[Container(padding: const EdgeInsets.all(9),decoration: BoxDecoration(color: accent.withValues(alpha:0.10),borderRadius: BorderRadius.circular(9)),child: Icon(icon,color:accent,size:23)),const Spacer(),Container(width:8,height:8,decoration:BoxDecoration(color:accent,shape:BoxShape.circle))]),
      const SizedBox(height:12),Text(title,style:const TextStyle(color:Color(0xFF47675A),fontWeight:FontWeight.w600)),
      Text(value,style:TextStyle(fontSize:32,fontWeight:FontWeight.w800,color:accent)),
      Text(detail,style:const TextStyle(color:Color(0xFF526477),fontSize:12))
    ])));
  Widget _records(List<Map<String,dynamic>> data,String Function(Map<String,dynamic>) title,String Function(Map<String,dynamic>) detail,[Widget? Function(Map<String,dynamic>)? controls]) => data.isEmpty ? const Padding(padding:EdgeInsets.symmetric(vertical:20),child:Text('Sin registros disponibles para este alcance o filtro.')) : Column(children:data.map((r)=>Card(color: Colors.white, elevation: 0, margin: const EdgeInsets.only(top: 8,bottom: 4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),side: const BorderSide(color:Color(0xFFDCE6DF))), child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(title(r),style:const TextStyle(fontWeight:FontWeight.bold)),Text(detail(r)),if(controls!=null) controls(r)??const SizedBox.shrink()])))).toList());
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
