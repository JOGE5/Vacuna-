import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, Brightness b) => MaterialApp(
  theme: vpTheme(b),
  home: Scaffold(
    body: Stack(
      children: [
        const Positioned.fill(child: VpAmbientBackground()),
        SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
      ],
    ),
  ),
);

void main() {
  setUp(() => VpMotion.debugEnabled = true);
  tearDown(() => VpMotion.debugEnabled = null);

  for (final b in Brightness.values) {
    testWidgets('Las animaciones corren sin errores (${b.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var tab = 'Lista';
      var taps = 0;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                const VpHero(child: Text('Encuentra dónde vacunarte')),
                Panel(onTap: () => taps++, child: const Text('Centro')),
                ActionButton('Reservar', () {}),
                Tabs(
                  const ['Lista', 'Mapa'],
                  tab,
                  (v) => setState(() => tab = v),
                ),
                const VpSkeleton(height: 20),
                const VpStateView.empty(title: 'Sin resultados'),
                VpNavBar(
                  selected: 0,
                  onSelect: (_) {},
                  items: const [
                    VpNavItem(Icons.home_outlined, 'Inicio'),
                    VpNavItem(Icons.explore_outlined, 'Explorar'),
                  ],
                ),
              ],
            ),
          ),
          b,
        ),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Centro')));
      await tester.pump(const Duration(milliseconds: 200));
      await mouse.moveTo(
        tester.getTopLeft(find.text('Encuentra dónde vacunarte')),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Centro'));
      await tester.tap(find.text('Mapa'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(taps, 1);
      expect(tab, 'Mapa');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('La transición 3D entre pantallas llega a la nueva ruta', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: vpTheme(Brightness.light),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const Text('Destino')),
            ),
            child: const Text('Ir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ir'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('Destino'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Con movimiento reducido no quedan animaciones en bucle', (
    tester,
  ) async {
    VpMotion.debugEnabled = null;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _app(const VpHero(child: Text('Hola')), Brightness.light),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
  });
}
