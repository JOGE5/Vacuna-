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
import 'package:flutter_application_1/core/mock_prediction_data.dart';
import 'package:flutter_application_1/models/entities.dart';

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

  test('El escenario simulado coincide con las siete barras', () {
    expect(SimulatedPrediction.weeklyTotal, 1049);
    expect(SimulatedPrediction.dailyAverage, 150);
    expect(SimulatedPrediction.peakDay.name, 'Martes');
    expect(SimulatedPrediction.peakDay.people, 193);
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
    expect(find.text('Resumen de predicción'), findsOneWidget);
    expect(find.text('1.049'), findsOneWidget);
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
    expect(find.text('Resumen de predicción'), findsNothing);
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
    expect(find.text('Resumen de predicción'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_predictivo_claro');

    await tester.tap(find.byTooltip('Activar modo oscuro'));
    await tester.pumpAndSettle();
    expect(admin.darkMode, isTrue);
    await _capture(tester, key, 'vacunaplus_predictivo_oscuro');

    await tester.ensureVisible(find.text('Afluencia por día'));
    await tester.pumpAndSettle();
    await _capture(tester, key, 'vacunaplus_predictivo_grafico');
    await tester.ensureVisible(find.text('Cómo funcionaría el modelo'));
    await tester.pumpAndSettle();
    await _capture(tester, key, 'vacunaplus_predictivo_bosque');
    await tester.dragUntilVisible(
      find.text('Estado del modelo'),
      find.byType(Scrollable).first,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    expect(find.text('No disponible'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'vacunaplus_predictivo_estado');
    await tester.pumpWidget(const SizedBox.shrink());
    admin.dispose();
  });
}
