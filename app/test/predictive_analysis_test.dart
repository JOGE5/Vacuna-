import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/auth_service.dart';
import 'package:flutter_application_1/core/pilot_replay_data.g.dart';
import 'package:flutter_application_1/models/entities.dart';
import 'package:flutter_application_1/widgets/page_shell.dart';

class _CoordinatorAuth implements AuthService {
  @override
  Future<AppUser> signIn(String email, String password) async => AppUser(
    'Coordinación',
    email,
    'Coordinador',
    true,
    id: 'coordinator-test',
  );

  @override
  Future<AppUser> signInWithGoogle() async =>
      throw const AuthException('No disponible');

  @override
  Future<void> signOut() async {}
}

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

  test('El artefacto coincide con el benchmark del piloto', () {
    final series = syntheticPilotReplay.series.first;
    expect(syntheticPilotReplay.series.length, 4);
    expect(series.observed, hasLength(91));
    expect(series.score(1).mae, closeTo(4.5777777778, 0.01));
    expect(series.score(7).comparable, 59);
    expect(series.score(14).comparable, 60);
    expect(series.forecasts[7], contains(null));
  });

  testWidgets('Solo Administración y Coordinación ven el acceso', (
    tester,
  ) async {
    final personal = AppStore();
    await personal.signIn('ana.torres@example.com', 'salud123');
    await tester.pumpWidget(
      VacunaPlusApp(initialRoute: '/more', store: personal),
    );
    expect(find.text('Análisis predictivo'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    personal.dispose();

    final coordinator = AppStore(auth: _CoordinatorAuth());
    await coordinator.signIn('coord@example.com', 'test');
    await tester.pumpWidget(
      VacunaPlusApp(initialRoute: '/more', store: coordinator),
    );
    expect(find.text('Análisis predictivo'), findsOneWidget);
    await tester.ensureVisible(find.text('Análisis predictivo'));
    await tester.tap(find.text('Análisis predictivo'));
    await tester.pumpAndSettle();
    expect(find.text('Piloto sintético'), findsOneWidget);
    expect(find.text('Pronóstico histórico'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    coordinator.dispose();
  });

  testWidgets('Ruta protegida y diseño usable en 320 px, claro y oscuro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final personal = AppStore();
    await personal.signIn('ana.torres@example.com', 'salud123');
    await tester.pumpWidget(
      VacunaPlusApp(initialRoute: '/predictive-analysis', store: personal),
    );
    expect(find.text('Piloto sintético'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    personal.dispose();

    final admin = AppStore();
    await admin.signIn('carlos.rojas@example.com', 'admin123');
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VacunaPlusApp(
          initialRoute: '/predictive-analysis',
          store: admin,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Piloto sintético'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_predictivo_claro');

    await tester.tap(find.byTooltip('Activar modo oscuro'));
    await tester.pumpAndSettle();
    expect(admin.darkMode, isTrue);
    await _capture(tester, key, 'vacunaplus_predictivo_oscuro');

    await tester.ensureVisible(find.text('7 días'));
    await tester.tap(find.text('7 días'));
    await tester.pumpAndSettle();
    expect(find.text('59 de 91'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Fecha anterior'));
    final previous = tester
        .widget<Text>(find.byKey(const ValueKey('pilot-date')))
        .data;
    await tester.tap(find.byTooltip('Fecha anterior'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('pilot-date'))).data,
      isNot(previous),
    );
    await _capture(tester, key, 'vacunaplus_piloto_grafico');
    await tester.ensureVisible(find.byKey(const ValueKey('pilot-stock')));
    await tester.enterText(find.byKey(const ValueKey('pilot-stock')), '140');
    await tester.ensureVisible(find.text('Dosis sin cubrir'));
    await tester.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    expect(find.text('Por encima del umbral'), findsOneWidget);
    await _capture(tester, key, 'vacunaplus_piloto_simulador');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    admin.dispose();
  });

  testWidgets('Filtros de sede y vacuna y escenario visible en escritorio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final admin = AppStore();
    await admin.signIn('carlos.rojas@example.com', 'admin123');
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: VacunaPlusApp(
          initialRoute: '/predictive-analysis',
          store: admin,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sede Norte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sede Sur').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('BCG'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pentavalente').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('14 días'));
    await tester.pumpAndSettle();
    expect(find.text('62 de 90'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    await _capture(tester, key, 'vacunaplus_piloto_escritorio');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    admin.dispose();
  });
  testWidgets('PageShell conserva el ancho de Más al volver desde el piloto', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = AppStore(auth: _CoordinatorAuth());
    await store.signIn('coord@example.com', 'test');
    await tester.pumpWidget(VacunaPlusApp(initialRoute: '/more', store: store));
    await tester.pumpAndSettle();
    expect(tester.widget<PageShell>(find.byType(PageShell)).maxWidth, 540);

    await tester.ensureVisible(find.text('Análisis predictivo'));
    await tester.tap(find.text('Análisis predictivo'));
    await tester.pumpAndSettle();
    expect(tester.widget<PageShell>(find.byType(PageShell)).maxWidth, 1040);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(tester.widget<PageShell>(find.byType(PageShell)).maxWidth, 540);
    expect(find.text('Análisis predictivo'), findsOneWidget);
    expect(store.signedIn, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    store.dispose();
  });
}
