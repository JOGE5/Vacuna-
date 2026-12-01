import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/auth_service.dart';
import 'package:flutter_application_1/widgets/common.dart';

/// Ninguna acción que falle puede dejar la pantalla muda: quien está
/// atendiendo tiene que saber si el registro se guardó o no.
void main() {
  late BuildContext contexto;
  Future<void> montar(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              contexto = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
  }

  testWidgets('Una regla de negocio incumplida se muestra tal cual', (
    tester,
  ) async {
    await montar(tester);
    final listo = await intentar(
      contexto,
      () => throw StateError('El lote ya no está disponible'),
    );
    await tester.pump();
    expect(listo, isFalse);
    expect(find.text('El lote ya no está disponible'), findsOneWidget);
  });

  testWidgets('Un error de autenticación muestra su propio mensaje', (
    tester,
  ) async {
    await montar(tester);
    await intentar(
      contexto,
      () => throw const AuthException('Tu cuenta está inactiva.'),
    );
    await tester.pump();
    expect(find.text('Tu cuenta está inactiva.'), findsOneWidget);
  });

  testWidgets('Un dato inválido muestra el motivo', (tester) async {
    await montar(tester);
    await intentar(contexto, () => throw ArgumentError('Indica el motivo'));
    await tester.pump();
    expect(find.text('Indica el motivo'), findsOneWidget);
  });

  testWidgets('Un fallo inesperado no deja la pantalla en silencio', (
    tester,
  ) async {
    await montar(tester);
    final listo = await intentar(
      contexto,
      // Lo que pasaría sin red o sin almacenamiento.
      () async => throw Exception('socket cerrado'),
      fallo: 'No se pudo guardar. Vuelve a intentarlo.',
    );
    await tester.pump();
    expect(listo, isFalse);
    expect(
      find.text('No se pudo guardar. Vuelve a intentarlo.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('socket'),
      findsNothing,
      reason: 'el detalle técnico no se le enseña a quien atiende',
    );
  });

  testWidgets('Cuando la acción termina bien avisa y devuelve true', (
    tester,
  ) async {
    await montar(tester);
    var ejecutada = false;
    final listo = await intentar(
      contexto,
      () => ejecutada = true,
      exito: 'Paciente registrado',
    );
    await tester.pump();
    expect(listo, isTrue);
    expect(ejecutada, isTrue);
    expect(find.text('Paciente registrado'), findsOneWidget);
  });

  test('Reservar un turno con un nombre incompleto lanza ArgumentError', () {
    final s = AppStore(now: () => DateTime(2026, 11, 30));
    addTearDown(s.dispose);
    final centro = s.centers.first;
    final dia = s.bookingDays(centro).first;
    final franja = s.bookingSlots(centro, dia).first;
    expect(
      () => s.reserve(centro, franja, 'Juan', 'CI 1234567', 'Influenza'),
      throwsArgumentError,
    );
  });
}
