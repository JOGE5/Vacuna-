import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/auth_service.dart';
import 'package:flutter_application_1/core/regional_demo.dart';
void main() {
 test('Demo: filtros, aprobación, despacho y auditoría sin cambiar inventario',() async {
   final s=AppStore(auth:RegionalDemoAuthService()); addTearDown(s.dispose);
   final d=RegionalDemo.of(s);
   expect(()=>d.perform('regional_decidir',{'p_id':1,'p_aprobar':true}),throwsStateError);
   await s.signIn('carlos.rojas@example.com','admin123');
   final before=s.stocks.map((x)=>x.quantity).toList();
   expect((d.metrics('El Alto',null,30)['sedes'] as List).length,1);
   d.perform('regional_decidir',{'p_id':1,'p_aprobar':true});
   d.perform('regional_despachar',{'p_id':1});
   expect(d.requests.first['estado'],'Despachada');
   expect(s.stocks.map((x)=>x.quantity).toList(),before);
   expect(d.audit.length,2);
 });
 test('Demo: alta, aceptación sintética, acceso y baja',() async {
   final s=AppStore(auth:RegionalDemoAuthService()); addTearDown(s.dispose);
   final d=RegionalDemo.of(s);await s.signIn('carlos.rojas@example.com','admin123');
   d.invite('prueba.regional@example.com','Prueba regional',1);
   final id=d.accounts.last['id'] as String; d.activate(id,'demo-clave-1234');
   await s.signOut(); await s.signIn('prueba.regional@example.com','demo-clave-1234');
   expect(s.signedIn,true);expect(s.isAdmin,false);
   await s.signOut();await s.signIn('carlos.rojas@example.com','admin123');
   d.perform('regional_desactivar',{'p_id':id});await s.signOut();
   await expectLater(s.signIn('prueba.regional@example.com','demo-clave-1234'),throwsA(isA<AuthException>()));
 });
}
