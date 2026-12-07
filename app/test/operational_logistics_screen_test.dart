import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/screens/operational_logistics_screen.dart';

Map<String, dynamic> fixture({bool empty = false}) => {
  'sedes': empty ? [] : [{'id': 1, 'nombre': 'TEST sede'}],
  'productos': empty ? [] : [{'id': 2, 'vacuna_id': 3, 'nombre': 'TEST producto'}],
  'solicitudes': empty ? [] : [{
    'id': 'test-solicitud', 'centro_id': 1, 'producto_id': 2,
    'centro': 'TEST sede', 'producto': 'TEST producto',
    'estado': 'Solicitada', 'solicitadas': 10, 'aprobadas': null,
    'despachadas': null, 'recibidas': 0,
  }],
  'lotes': empty ? [] : [{
    'id': 4, 'centro_id': 1, 'producto_id': 2, 'codigo': 'TEST-LOTE',
    'centro': 'TEST sede', 'estado_operativo': 'Habilitado',
    'vence': '2026-12-31', 'cantidad': 10,
  }],
  'indicadores': {'vacunaciones_hoy': 1, 'lotes_agotados': 0,
    'lotes_pendientes': 0, 'reposiciones_abiertas': empty ? 0 : 1},
};

void main() {
  testWidgets('panel no presenta registros ficticios si API devuelve vacío', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: OperationalLogisticsScreen(
      isAdmin: false, rpc: (name, _) async {
        expect(name, 'sal_panel_logistico');
        return fixture(empty: true);
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('No hay productos aprobados.'), findsOneWidget);
    expect(find.text('Sin solicitudes registradas.'), findsOneWidget);
    expect(find.textContaining('TEST-LOTE'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('operador consulta datos y no puede aprobar; administrador sí', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final admin in [false, true]) {
      await tester.pumpWidget(MaterialApp(home: OperationalLogisticsScreen(
        key: ValueKey(admin), isAdmin: admin, rpc: (name, _) async => fixture(),
      )));
      await tester.pumpAndSettle();
      expect(find.text('TEST-LOTE · 10 dosis'), findsOneWidget);
      expect(find.text('Aprobar / rechazar'), admin ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('consulta de protocolo muestra fuente y versión del servidor', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: OperationalLogisticsScreen(
      isAdmin: false, rpc: (name, params) async {
        if (name == 'sal_panel_logistico') return fixture();
        expect(name, 'sal_protocolos');
        expect(params, {'p_centro': 1, 'p_vacuna': 3});
        return [{'producto_id': 2, 'titulo': 'TEST documento no clínico', 'version': 'v1',
          'fabricante': 'TEST', 'presentacion': 'TEST', 'fuente': 'Fixture sintética',
          'revisado_en': '2026-12-07'}];
      },
    )));
    await tester.pumpAndSettle();
    final center = find.byType(DropdownButton<int>).at(0);
    await tester.ensureVisible(center);
    await tester.tap(center);
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEST sede').last);
    await tester.pumpAndSettle();
    final product = find.byType(DropdownButton<int>).at(1);
    await tester.ensureVisible(product);
    await tester.tap(product);
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEST producto').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Consultar protocolos aprobados'));
    await tester.tap(find.text('Consultar protocolos aprobados'));
    await tester.pumpAndSettle();
    expect(find.text('TEST documento no clínico · v1'), findsOneWidget);
    expect(find.textContaining('Fuente: Fixture sintética'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
