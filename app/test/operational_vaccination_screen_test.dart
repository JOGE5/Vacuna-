import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/screens/operational_vaccination_screen.dart';

void main() {
  testWidgets('recupera borrador, no confirma por timeout y muestra comprobante',
      (tester) async {
    final pending = <String, dynamic>{
      'id': 'ac300000-0000-4000-8000-000000000001',
      'estado': 'pendiente',
      'paciente': 'Paciente sintético',
      'campana': 'Campaña sintética',
      'lote': 'TEST-LOTE',
      'dosis': 'Dosis 1',
      'fecha': '2026-12-07',
    };
    final confirmed = {
      ...pending,
      'estado': 'confirmado',
      'respuesta': {'vacunacion_id': 19},
    };
    var server = pending;
    await tester.pumpWidget(MaterialApp(
      home: OperationalVaccinationScreen(rpc: (name, params) async {
        expect(name, 'sal_piloto_borrador');
        if (params['p_accion'] == 'consultar') return server;
        if (params['p_accion'] == 'confirmar') {
          expect(params['p_id'], pending['id']);
          server = confirmed;
          throw StateError('timeout después de guardar');
        }
        throw StateError('Operación inesperada');
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Revisión de operación pendiente'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirmar registro sintético'));
    await tester.tap(find.text('Confirmar registro sintético'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante: 19'), findsNothing);
    expect(find.textContaining('No se pudo confirmar'), findsOneWidget);
    await tester.ensureVisible(find.text('Consultar / recuperar del servidor'));
    await tester.tap(find.text('Consultar / recuperar del servidor'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante: 19'), findsOneWidget);
    expect(find.text('Confirmar registro sintético'), findsNothing);
  });

  testWidgets('no ofrece campañas ficticias si el servidor está vacío',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: OperationalVaccinationScreen(rpc: (name, params) async {
        if (name == 'sal_piloto_borrador') return null;
        expect(name, 'sal_piloto_contexto');
        return [];
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No hay campañas activas autorizadas en esta sede.'), findsOneWidget);
    expect(find.text('Preparar registro sintético'), findsNothing);
  });
}
