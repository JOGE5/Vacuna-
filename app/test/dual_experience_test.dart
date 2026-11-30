import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/widgets/centers_map.dart';

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    final fonts = FontLoader('VacunaSans');
    fonts.addFont(
      Future.value(
        ByteData.sublistView(
          await File('assets/fonts/Roboto-Regular.ttf').readAsBytes(),
        ),
      ),
    );
    await fonts.load();
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root != null) {
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        Future.value(
          ByteData.sublistView(
            await File(
              '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytes(),
          ),
        ),
      );
      await icons.load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(
    () => mapTileProvider = () => NetworkTileProvider(
      cachingProvider: const DisabledMapCachingProvider(),
    ),
  );

  testWidgets('Los dos accesos son visibles y ciudadanía abre Mi turno', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = AppStore();
    addTearDown(store.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VacunaPlusApp(store: store),
      ),
    );
    await tester.runAsync(
      () async => precacheImage(
        const AssetImage('assets/images/equipo_medico.png'),
        key.currentContext!,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Personal de salud'), findsOneWidget);
    expect(find.text('Ciudadanía'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_dos_accesos');

    await tester.tap(find.text('Ciudadanía'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () async => precacheImage(
        const AssetImage('assets/images/vacuna.png'),
        key.currentContext!,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola, invitado'), findsOneWidget);
    expect(find.text('Mi turno'), findsOneWidget);
    await _capture(tester, key, 'vacunaplus_ciudadania_inicio');
    await tester.tap(find.text('Mi turno'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes un turno en esta sesión'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La reserva muestra su comprobante solo en la sesión actual', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = AppStore(now: () => DateTime(2026, 11, 16, 8));
    addTearDown(store.dispose);
    store.enterAsGuest();
    final appointment = store.reserve(
      store.centers.first,
      DateTime(2026, 11, 16, 9),
      'Persona Ejemplo',
      'CI 9876543',
      'Influenza estacional',
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VacunaPlusApp(initialRoute: '/mi-turno', store: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(appointment.code), findsOneWidget);
    expect(find.text('Copiar comprobante'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_mi_turno');
    await store.signOut();
    await tester.pump();
    expect(find.text('Aún no tienes un turno en esta sesión'), findsOneWidget);
  });

  testWidgets('La vista ciudadana no abre la agenda del personal', (
    tester,
  ) async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.enterAsGuest();
    await tester.pumpWidget(
      VacunaPlusApp(initialRoute: '/turnos/atrasados', store: store),
    );
    await tester.pumpAndSettle();
    expect(find.text('Elige cómo quieres entrar'), findsOneWidget);
    expect(find.text('Agenda de atención'), findsNothing);
  });

  testWidgets('Personal ve tareas y turnos atrasados sin atención', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var clock = DateTime(2026, 11, 16, 8);
    final store = AppStore(now: () => clock);
    addTearDown(store.dispose);
    final appointment = store.reserve(
      store.centers.first,
      DateTime(2026, 11, 16, 9),
      'Persona Ejemplo',
      'CI 9876543',
      'Influenza estacional',
    );
    clock = DateTime(2026, 11, 16, 10);
    await store.signIn('ana.torres@example.com', 'salud123');
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VacunaPlusApp(initialRoute: '/home', store: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Turnos atrasados: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_personal_hoy');
    await tester.ensureVisible(find.text('Turnos atrasados: 1'));
    await tester.tap(find.text('Turnos atrasados: 1'));
    await tester.pumpAndSettle();
    expect(find.text('Atrasados (1)'), findsOneWidget);
    expect(find.textContaining(appointment.code), findsOneWidget);
    expect(find.text('Atender'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
