import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/esquema_vacunacion.dart';
import 'package:flutter_application_1/models/entities.dart';

/// Cada regla del esquema con un caso que la dispara y otro que no: es la
/// evidencia de verificación que pide el informe para la característica
/// «seguridad física» de la ISO/IEC 25010:2023.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final hoy = DateTime(2026, 11, 30);
  final esquema = EsquemaVacunacion.provisional();

  Patient adulto() => Patient('Ana', 'Pérez', 'CI 111', DateTime(1990, 1, 1));
  Patient bebe(int mesesDeVida) => Patient(
    'Luis',
    'Quispe',
    'CI 222',
    DateTime(hoy.year, hoy.month - mesesDeVida, hoy.day),
  );
  Vaccination dosis(Patient p, String vacuna, int numero, DateTime fecha) =>
      Vaccination(
        p,
        vacuna,
        'Dosis $numero',
        'LOTE-1',
        fecha,
        'Centro San Martín',
        'Ana Torres',
        numero: numero,
      );
  List<String> codigos(
    Patient p,
    String vacuna,
    int numero,
    List<Vaccination> historial, {
    DateTime? fecha,
  }) => esquema
      .evaluar(
        paciente: p,
        vacuna: vacuna,
        numero: numero,
        fecha: fecha ?? hoy,
        historial: historial,
      )
      .map((h) => h.codigo)
      .toList();

  group('Dosis repetida', () {
    test('bloquea una dosis que ya consta', () {
      final p = adulto();
      final codes = codigos(p, 'Hepatitis B', 1, [
        dosis(p, 'Hepatitis B', 1, DateTime(2026, 1, 10)),
      ]);
      expect(codes, contains('dosis-duplicada'));
    });
    test('no bloquea a otro paciente con la misma vacuna', () {
      final otro = Patient('Rosa', 'Mamani', 'CI 999', DateTime(1990, 1, 1));
      final codes = codigos(adulto(), 'Hepatitis B', 1, [
        dosis(otro, 'Hepatitis B', 1, DateTime(2026, 1, 10)),
      ]);
      expect(codes, isNot(contains('dosis-duplicada')));
    });
  });

  group('Vacuna que se repite cada año', () {
    test('bloquea la influenza si la del año en curso sigue vigente', () {
      final p = adulto();
      final codes = codigos(p, 'Influenza estacional', 1, [
        dosis(p, 'Influenza estacional', 1, DateTime(2026, 6, 1)),
      ]);
      expect(codes, contains('revacunacion-anticipada'));
    });
    test('permite la campaña siguiente cuando la vigencia venció', () {
      final p = adulto();
      final codes = codigos(p, 'Influenza estacional', 1, [
        dosis(p, 'Influenza estacional', 1, DateTime(2025, 4, 15)),
      ]);
      expect(codes, isEmpty);
    });
  });

  group('Intervalo mínimo', () {
    test('bloquea la segunda dosis antes del intervalo', () {
      final p = adulto();
      final codes = codigos(p, 'Hepatitis B', 2, [
        dosis(p, 'Hepatitis B', 1, hoy.subtract(const Duration(days: 10))),
      ]);
      expect(codes, contains('intervalo-minimo'));
    });
    test('la permite cuando el intervalo se cumplió', () {
      final p = adulto();
      final codes = codigos(p, 'Hepatitis B', 2, [
        dosis(p, 'Hepatitis B', 1, hoy.subtract(const Duration(days: 28))),
      ]);
      expect(codes, isEmpty);
    });
  });

  group('Edad mínima', () {
    test('bloquea SRP antes del año de vida', () {
      expect(codigos(bebe(8), 'SRP', 1, []), contains('edad-minima'));
    });
    test('la permite pasado el año', () {
      expect(codigos(bebe(14), 'SRP', 1, []), isNot(contains('edad-minima')));
    });
  });

  group('Edad máxima', () {
    test('bloquea la segunda dosis pediátrica de influenza en un adulto', () {
      final p = adulto();
      final codes = codigos(p, 'Influenza estacional', 2, [
        dosis(
          p,
          'Influenza estacional',
          1,
          hoy.subtract(const Duration(days: 30)),
        ),
      ]);
      expect(codes, contains('edad-maxima'));
    });
    test('la permite en un niño dentro del rango', () {
      final p = bebe(24);
      final codes = codigos(p, 'Influenza estacional', 2, [
        dosis(
          p,
          'Influenza estacional',
          1,
          hoy.subtract(const Duration(days: 30)),
        ),
      ]);
      expect(codes, isNot(contains('edad-maxima')));
    });
  });

  group('Avisos que no bloquean', () {
    test('señala la dosis previa ausente sin impedir la aplicación', () {
      final hallazgos = esquema.evaluar(
        paciente: adulto(),
        vacuna: 'Hepatitis B',
        numero: 2,
        fecha: hoy,
        historial: const [],
      );
      expect(hallazgos.map((h) => h.codigo), contains('dosis-previa-ausente'));
      expect(
        hallazgos.every((h) => !h.bloquea),
        isTrue,
        reason: 'la dosis previa puede constar en el RNVe, no en esta app',
      );
    });
    test('señala al paciente sin fecha de nacimiento', () {
      final sinFecha = Patient('Sin', 'Fecha', 'CI 333', null);
      expect(codigos(sinFecha, 'SRP', 1, []), contains('sin-fecha-nacimiento'));
    });
    test('señala una vacuna que el esquema no contempla', () {
      expect(
        codigos(adulto(), 'Fiebre amarilla', 1, []),
        contains('sin-esquema'),
      );
    });
  });

  group('Dosis que corresponde', () {
    test('sugiere la primera cuando no hay historial', () {
      expect(
        esquema
            .siguienteDosis(adulto(), 'Hepatitis B', const [], fecha: hoy)
            ?.numero,
        1,
      );
    });
    test('sugiere la siguiente del esquema', () {
      final p = adulto();
      expect(
        esquema.siguienteDosis(p, 'Hepatitis B', [
          dosis(p, 'Hepatitis B', 1, DateTime(2026, 1, 1)),
        ], fecha: hoy)?.numero,
        2,
      );
    });
    test('vuelve a sugerir la anual cuando venció la vigencia', () {
      final p = adulto();
      expect(
        esquema.siguienteDosis(p, 'Influenza estacional', [
          dosis(p, 'Influenza estacional', 1, DateTime(2024, 5, 1)),
        ], fecha: hoy)?.numero,
        1,
      );
    });
  });

  test('El store no guarda ni descuenta inventario si una regla bloquea', () {
    final s = AppStore(now: () => hoy);
    addTearDown(s.dispose);
    final paciente = s.patients.first;
    final lote = s.stocks.firstWhere((e) => e.vaccine == 'COVID-19');
    final antes = s.vaccinations.length;
    final cantidad = lote.quantity;
    expect(
      () => s.addVaccination(
        // El refuerzo de COVID-19 de esta paciente ya está registrado.
        Vaccination(
          paciente,
          'COVID-19',
          'Refuerzo',
          lote.lot,
          hoy,
          lote.center,
          'Ana Torres',
          numero: 3,
        ),
        lote,
        null,
      ),
      throwsStateError,
    );
    expect(s.vaccinations.length, antes);
    expect(lote.quantity, cantidad);
  });

  test('Los avisos quedan escritos en el registro guardado', () {
    final s = AppStore(now: () => hoy);
    addTearDown(s.dispose);
    final lote = s.stocks.firstWhere((e) => e.lot == 'INF-2601');
    final paciente = Patient('Nuevo', 'Paciente', 'CI 777', null);
    final registro = Vaccination(
      paciente,
      'Influenza estacional',
      'Dosis 1',
      lote.lot,
      hoy,
      lote.center,
      'Ana Torres',
      numero: 1,
    );
    s.addVaccination(registro, lote, null);
    expect(registro.avisos, isNotEmpty);
    expect(registro.avisos.first, contains('fecha de nacimiento'));
  });

  test('La edad se escribe como la leería una persona', () {
    expect(textoEdad(0), 'el nacimiento');
    expect(textoEdad(180), '6 meses');
    expect(textoEdad(365), '1 año');
    expect(textoEdad(3285), '9 años');
  });

  testWidgets('La pantalla de registro impide guardar y dice por qué', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(540, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppStore(now: () => hoy);
    addTearDown(s.dispose);
    await tester.pumpWidget(
      VacunaPlusApp(store: s, initialRoute: '/vaccination'),
    );
    await tester.pumpAndSettle();
    // Campaña de influenza y, a mano, la segunda dosis: es pediátrica y la
    // paciente seleccionada es adulta.
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Campaña Influenza 2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dosis 2').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('se aplica hasta'), findsOneWidget);
    final boton = find.widgetWithText(ElevatedButton, 'Guardar vacunación');
    expect(tester.widget<ElevatedButton>(boton).onPressed, isNull);
    expect(s.vaccinations.where((v) => v.doseNumber == 2), isEmpty);
  });
}
