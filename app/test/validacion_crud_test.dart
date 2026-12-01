import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/validators.dart';

/// Los formularios de alta y edición pasaban por un diálogo compartido que
/// elegía el validador comparando el texto de la etiqueta, así que todo lo que
/// no se llamara «Correo», «Cantidad» o «Contraseña» entraba solo con «no
/// vacío». Esto fija lo que cada campo exige ahora.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Nombre de persona', () {
    test('exige nombre y apellido', () {
      expect(Validators.fullName('Ana'), 'Introduce nombre y apellido');
      expect(Validators.fullName('  '), 'Este campo es obligatorio');
    });
    test('rechaza iniciales sueltas', () {
      expect(Validators.fullName('A T'), isNotNull);
    });
    test('acepta un nombre completo', () {
      expect(Validators.fullName('Ana Torres'), isNull);
      expect(Validators.fullName('  Juan Pablo Martínez  '), isNull);
    });
  });

  group('Texto con mínimo', () {
    test('rechaza lo que es demasiado corto', () {
      expect(Validators.text(4)(' ab '), 'Usa al menos 4 caracteres');
    });
    test('acepta a partir del mínimo', () {
      expect(Validators.text(4)(' Norte '), isNull);
    });
  });

  group('Teléfono obligatorio', () {
    test('no admite vacío, a diferencia del opcional del paciente', () {
      expect(Validators.requiredPhone(''), 'Este campo es obligatorio');
      expect(Validators.phone(''), isNull);
    });
    test('rechaza lo que no es un teléfono', () {
      expect(Validators.requiredPhone('no soy un teléfono'), isNotNull);
    });
    test('acepta un número boliviano', () {
      expect(Validators.requiredPhone('+591 2 2000001'), isNull);
    });
  });

  group('Cantidad de dosis', () {
    test('rechaza cero, negativos y texto', () {
      for (final v in ['0', '-5', 'muchas', '']) {
        expect(Validators.quantity(v), isNotNull, reason: 'valor «$v»');
      }
    });
    test('pone tope a una cifra imposible', () {
      expect(Validators.quantity('999999'), contains('Como máximo'));
    });
    test('acepta una entrada normal', () {
      expect(Validators.quantity('250'), isNull);
    });
  });

  testWidgets('No deja crear dos centros con el mismo nombre', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    final antes = s.centers.length;
    await tester.pumpWidget(VacunaPlusApp(store: s, initialRoute: '/centers'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Añadir centro'));
    await tester.tap(find.text('Añadir centro'));
    await tester.pumpAndSettle();
    // El nombre repetido es el que rompe la búsqueda de lotes y turnos, que
    // se hace por nombre de centro.
    await tester.enterText(find.byType(TextFormField).at(0), 'Centro Norte');
    await tester.enterText(find.byType(TextFormField).at(1), 'Av. Busch 740');
    await tester.enterText(find.byType(TextFormField).at(2), '+591 2 2000009');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Ya existe un centro con este nombre'), findsOneWidget);
    expect(find.text('Añadir centro'), findsWidgets, reason: 'sigue abierto');
    expect(s.centers.length, antes);
  });

  testWidgets('El alta de centro exige un teléfono de verdad', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    await tester.pumpWidget(VacunaPlusApp(store: s, initialRoute: '/centers'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Añadir centro'));
    await tester.tap(find.text('Añadir centro'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Centro Oeste');
    await tester.enterText(find.byType(TextFormField).at(1), 'Calle 5 nro 20');
    // El filtro de tecleo no deja que las letras lleguen al campo.
    await tester.enterText(find.byType(TextFormField).at(2), 'llamar nomás');
    await tester.pump();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(2))
          .controller!
          .text
          .trim(),
      isEmpty,
      reason: 'ninguna letra llega al campo; el espacio sí es válido',
    );
    // Y lo que sí son cifras todavía tiene que parecer un teléfono.
    await tester.enterText(find.byType(TextFormField).at(2), '12');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Introduce un teléfono válido'), findsOneWidget);
  });

  testWidgets('El error aparece al escribir, no al pulsar Guardar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    await tester.pumpWidget(VacunaPlusApp(store: s, initialRoute: '/centers'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Añadir centro'));
    await tester.tap(find.text('Añadir centro'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Sur');
    await tester.pumpAndSettle();
    expect(
      find.text('Usa al menos 4 caracteres'),
      findsOneWidget,
      reason: 'sin haber tocado Guardar',
    );
  });

  testWidgets('La entrada de inventario rechaza un lote inexistente', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    await tester.pumpWidget(
      VacunaPlusApp(store: s, initialRoute: '/inventory'),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Registrar entrada'));
    await tester.tap(find.text('Registrar entrada'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'NO-EXISTE');
    await tester.enterText(find.byType(TextFormField).at(1), '50');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Ese lote no está registrado'), findsOneWidget);
    expect(
      find.textContaining('Usa INF-2601'),
      findsNothing,
      reason: 'el mensaje de error ya no filtra los lotes de la maqueta',
    );
  });

  testWidgets('La entrada de inventario acepta el lote aunque varíe la caja', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    final lote = s.stocks.firstWhere((e) => e.lot == 'INF-2601');
    final antes = lote.quantity;
    await tester.pumpWidget(
      VacunaPlusApp(store: s, initialRoute: '/inventory'),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Registrar entrada'));
    await tester.tap(find.text('Registrar entrada'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), ' inf-2601 ');
    await tester.enterText(find.byType(TextFormField).at(1), '40');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(lote.quantity, antes + 40);
  });

  testWidgets('No deja crear un usuario con un correo ya registrado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore();
    addTearDown(s.dispose);
    await s.signIn('carlos.rojas@example.com', 'admin123');
    final antes = s.users.length;
    await tester.pumpWidget(VacunaPlusApp(store: s, initialRoute: '/users'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crear usuario'));
    await tester.tap(find.text('Crear usuario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Ana');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ANA.TORRES@example.com',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Introduce nombre y apellido'), findsOneWidget);
    expect(find.text('Este correo ya está registrado'), findsOneWidget);
    expect(s.users.length, antes);
  });
}
