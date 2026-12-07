import 'app_store.dart';
import 'auth_service.dart';
import '../models/entities.dart';

/// Datos aislados por instancia AppStore; nunca se envían a Supabase.
class RegionalDemo {
  RegionalDemo(this.store);
  final AppStore store;
  static final _instances = Expando<RegionalDemo>();
  static RegionalDemo of(AppStore store) => _instances[store] ??= RegionalDemo(store);
  late final centers = <Map<String,dynamic>>[
    for (var i=0;i<store.centers.length;i++) {'id':i+1,'nombre':store.centers[i].name,'municipio':'La Paz','codigo_oficial':'DEMO-${i+1}','horario':store.centers[i].hours,'verificado':true,'abierto':store.centers[i].active},
    {'id':100,'nombre':'Centro El Alto (sintético)','municipio':'El Alto','codigo_oficial':'DEMO-100','horario':'Lun–Vie 08:00–16:00','verificado':true,'abierto':true},
  ];
  late final accounts = <Map<String,dynamic>>[for(final u in store.users.where((u)=>u.role=='Personal de salud')) {'id':u.id,'nombre':u.name,'correo':u.email,'rol':u.role,'activo':u.active,'centro_id':1,'centro':centers.first['nombre']}];
  final requests = <Map<String,dynamic>>[
    {'id':1,'centro_id':1,'centro':'Centro San Martín','vacuna':'Influenza estacional','cantidad':100,'estado':'Pendiente'},
    {'id':2,'centro_id':100,'centro':'Centro El Alto (sintético)','vacuna':'SRP','cantidad':80,'estado':'Pendiente'},
  ];
  final alerts = <Map<String,dynamic>>[{'id':1,'centro':'Centro Sur','tipo':'Lote vencido (demo)','estado':'Abierta'}];
  final audit = <Map<String,dynamic>>[];

  void log(String action,Object? id) => audit.insert(0,{'fecha':DateTime.now().toIso8601String(),'accion':action,'entidad':id,'resultado':'ok (demo)','correlacion':'DEMO-${audit.length+1}'});
  Map<String,dynamic> metrics(String? municipality,int? center,int days) {
    final now=store.now(); final start=DateTime(now.year,now.month,now.day).subtract(Duration(days:days-1));
    return {'corte':now.toIso8601String(),'desde':start.toIso8601String().split('T').first,'hasta':now.toIso8601String().split('T').first,'fuente':'Fixtures locales · DEMOSTRACIÓN','sedes':[
      for(final c in centers.where((c)=>(municipality==null||c['municipio']==municipality)&&(center==null||c['id']==center)))
      {...c,'dosis_registradas':store.vaccinations.where((v)=>v.center==c['nombre']&&!v.date.isBefore(start)&&!v.date.isAfter(now)).length,'stock_no_vencido':store.availableStocks.where((v)=>v.center==c['nombre']).fold<int>(0,(a,b)=>a+b.quantity),'solicitudes_pendientes':requests.where((r)=>r['centro_id']==c['id']&&r['estado']=='Pendiente').length,'citas':store.appointments.where((a)=>a.center==c['nombre']&&!a.slot.isBefore(start)&&!a.slot.isAfter(now)).length,'llegadas':store.appointments.where((a)=>a.center==c['nombre']&&a.attended&&!a.slot.isBefore(start)&&!a.slot.isAfter(now)).length}
    ]};
  }
  void perform(String rpc,Map<String,dynamic> p) {
    if(!store.isAdmin) throw StateError('Demo sin autorización');
    if(rpc=='regional_desactivar') { final r=accounts.firstWhere((r)=>r['id']==p['p_id']); r['activo']=false; for(final u in store.users.where((u)=>u.id==r['id'])) {u.active=false;} }
    else if(rpc=='regional_asignar_rol') {final r=accounts.firstWhere((r)=>r['id']==p['p_id']&&r['activo']==true); if(!['Personal de salud','Responsable de sede'].contains(p['p_rol']))throw StateError('Rol inválido');r['rol']=p['p_rol'];for(final u in store.users.where((u)=>u.id==r['id'])){u.role=p['p_rol'] as String;}}
    else if(rpc=='regional_generar_alertas') {for(final q in requests.where((q)=>q['estado']=='Pendiente')){final id=1000+(q['id'] as int);if(!alerts.any((a)=>a['id']==id))alerts.add({'id':id,'centro':q['centro'],'tipo':'Solicitud pendiente (demo)','estado':'Abierta'});}}
    else if(rpc=='regional_decidir') { final r=requests.firstWhere((r)=>r['id']==p['p_id']); if(r['estado']!='Pendiente') throw StateError('Estado incompatible'); r['estado']=p['p_aprobar']==true?'Aprobada':'Rechazada'; }
    else if(rpc=='regional_despachar') {final r=requests.firstWhere((r)=>r['id']==p['p_id']); if(r['estado']!='Aprobada') throw StateError('Estado incompatible');r['estado']='Despachada';}
    else if(rpc=='regional_alerta_estado') {final r=alerts.firstWhere((r)=>r['id']==p['p_id']);r['estado']=p['p_estado'];}
    else if(rpc=='regional_editar_centro') {final r=centers.firstWhere((r)=>r['id']==p['p_id']);r.addAll({'horario':p['p_horario'],'codigo_oficial':p['p_codigo'],'municipio':p['p_municipio'],'verificado':true});}
    else {throw StateError('Operación desconocida');}
    log(rpc,p['p_id']);
  }
  void activate(String id,String password) {
    if(!store.isAdmin || store.auth is! RegionalDemoAuthService) throw StateError('Demo no autorizada');
    final r=accounts.firstWhere((r)=>r['id']==id&&r['pendiente']==true);
    final user=AppUser(r['nombre'] as String,r['correo'] as String,r['rol'] as String,true,id:id);
    (store.auth as RegionalDemoAuthService).registerSynthetic(user,password);
    store.users.add(user);r['activo']=true;r['pendiente']=false;log('activar_invitacion_demo',id);
  }
  void invite(String email,String name,int center) {
    if(!store.isAdmin||!email.endsWith('@example.com')||accounts.any((a)=>a['correo']==email)) throw StateError('Cuenta duplicada o acceso denegado');
    final c=centers.firstWhere((c)=>c['id']==center); final id='demo-invite-${accounts.length+1}';
    accounts.add({'id':id,'nombre':name,'correo':email,'rol':'Personal de salud','activo':false,'centro_id':center,'centro':c['nombre'],'pendiente':true});log('invitacion_simulada',id);
  }
}
