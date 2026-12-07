import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/design_system/design_system.dart';
import 'package:flutter_application_1/screens/design_system_gallery_screen.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

Widget gallery(Brightness brightness, {double textScale = 1}) => StoreScope(
  store: AppStore(),
  child: MaterialApp(
    theme: vpTheme(brightness),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        textScaler: TextScaler.linear(textScale),
      ),
      child: const DesignSystemGalleryScreen(),
    ),
  ),
);

void main() {
  for (final (name, c) in [
    ('claro', VpColors.light),
    ('oscuro', VpColors.dark),
  ]) {
    group('Contraste del tema $name', () {
      final text = <String, (Color, Color)>{
        'text/surface': (c.text, c.surface),
        'text/background': (c.text, c.background),
        'text/surfaceSubtle': (c.text, c.surfaceSubtle),
        'textMuted/surface': (c.textMuted, c.surface),
        'textMuted/background': (c.textMuted, c.background),
        'textMuted/surfaceSubtle': (c.textMuted, c.surfaceSubtle),
        'brand/surface': (c.brand, c.surface),
        'brand/background': (c.brand, c.background),
        'onBrand/brand': (c.onBrand, c.brand),
        'onBrandSubtle/brandSubtle': (c.onBrandSubtle, c.brandSubtle),
        'danger/surface': (c.danger.icon, c.surface),
        for (final (t, k) in [
          ('success', c.success),
          ('info', c.info),
          ('warning', c.warning),
          ('danger', c.danger),
          ('offline', c.offline),
        ])
          '$t: texto/fondo': (k.onContainer, k.container),
      };
      for (final MapEntry(key: pair, value: (fg, bg)) in text.entries) {
        test('$pair ≥ 4,5:1', () {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
        });
      }

      final ui = <String, (Color, Color)>{
        'borde de campo/surface': (c.borderStrong, c.surface),
        'borde de campo/background': (c.borderStrong, c.background),
        for (final (t, k) in [
          ('success', c.success),
          ('info', c.info),
          ('warning', c.warning),
          ('danger', c.danger),
          ('offline', c.offline),
        ])
          '$t: icono/fondo': (k.icon, k.container),
      };
      for (final MapEntry(key: pair, value: (fg, bg)) in ui.entries) {
        test('$pair ≥ 3:1', () {
          expect(contrast(fg, bg), greaterThanOrEqualTo(3));
        });
      }
    });
  }

  test('Los marcadores del mapa contrastan con las teselas claras', () {
    const tile = Color(0xFFF2EFE9);
    expect(contrast(VpColors.mapOpen, tile), greaterThanOrEqualTo(3));
    expect(contrast(VpColors.mapClosed, tile), greaterThanOrEqualTo(3));
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'Galería cumple las pautas de accesibilidad (${brightness.name})',
      (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = const Size(390, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(gallery(brightness));
        await tester.pump(const Duration(milliseconds: 600));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      },
    );

    testWidgets(
      'Galería con texto al 200 % no se desborda (${brightness.name})',
      (tester) async {
        tester.view.physicalSize = const Size(390, 12000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(gallery(brightness, textScale: 2));
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('El modo oscuro cambia el tema sin filtros de color', (
    tester,
  ) async {
    final store = AppStore();
    await tester.pumpWidget(
      VacunaPlusApp(initialRoute: '/design-system', store: store),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ColorFiltered), findsNothing);
    BuildContext ctx = tester.element(find.byType(DesignSystemGalleryScreen));
    expect(Theme.of(ctx).brightness, Brightness.light);

    store.toggleDarkMode();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    ctx = tester.element(find.byType(DesignSystemGalleryScreen));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(ctx.vp.surface, VpColors.dark.surface);
    expect(find.byType(ColorFiltered), findsNothing);
  });

  testWidgets('El estado no depende solo del color: la insignia lleva icono', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: vpTheme(Brightness.light),
        home: const Scaffold(body: StatusBadge('Cerrado')),
      ),
    );
    expect(find.byIcon(VpTone.danger.icon), findsOneWidget);
    expect(find.text('Cerrado'), findsOneWidget);
  });

  testWidgets('VpInfoRow dice que falta el dato en vez de dejarlo vacío', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: vpTheme(Brightness.light),
        home: const Scaffold(
          body: VpInfoRow(icon: Icons.phone, label: 'Teléfono', value: ''),
        ),
      ),
    );
    expect(
      find.text('Sin información. Confírmalo con el centro.'),
      findsOneWidget,
    );
  });
}
