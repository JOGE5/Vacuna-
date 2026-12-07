import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/app.dart';
import 'package:flutter_application_1/citizen/citizen_controller.dart';
import 'package:flutter_application_1/citizen/citizen_repository.dart';
import 'package:flutter_application_1/citizen/demo_citizen_repository.dart';
import 'package:flutter_application_1/citizen/location.dart';
import 'package:flutter_application_1/citizen/models.dart';
import 'package:flutter_application_1/citizen/screens/booking_flow_screen.dart';
import 'package:flutter_application_1/citizen/screens/citizen_shell.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/screens/appointments_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _now = DateTime(2026, 12, 7, 9);

Map<String, dynamic> _catalogJson() => {
  'generado_en': '2026-12-07T13:00:00Z',
  'centros': [
    {
      'id': 1,
      'nombre': 'Centro Uno',
      'direccion': 'Calle 1',
      'municipio': 'La Paz',
      'zona': 'Sopocachi',
      'lat': -16.5,
      'lng': -68.12,
      'estado_verificacion': 'verificado',
      'fuente_url': 'https://example.org/fuente',
      'fecha_verificacion': '2026-12-01',
      'ofrece_vacunacion': true,
      'agenda': [
        for (var d = 1; d <= 5; d++)
          {'dia': d, 'apertura': '08:00', 'cierre': '16:00'},
      ],
      'vacunas': ['Influenza estacional'],
      'fotos': [],
    },
    {
      'id': 2,
      'nombre': 'Centro Dos',
      'direccion': 'Calle 2',
      'municipio': 'El Alto',
      'lat': -16.51,
      'lng': -68.16,
      'estado_verificacion': 'pendiente',
      'ofrece_vacunacion': false,
      'agenda': [],
      'vacunas': [],
      'fotos': [],
    },
  ],
  'campanas': [
    {
      'id': 10,
      'nombre': 'Influenza 2026',
      'descripcion': '',
      'vacuna_id': 1,
      'vacuna': 'Influenza estacional',
      'poblacion_objetivo': 'Personas mayores de 60 años',
      'centro_id': 1,
      'fecha_inicio': '2026-12-01',
      'fecha_fin': '2026-12-31',
      'estado': 'Activa',
      'motivo_suspension': '',
    },
  ],
  'contenido': [],
};

Map<String, dynamic> _appointmentJson(
  String id,
  int slot, {
  String estado = 'confirmada',
}) => {
  'id': id,
  'codigo': 'VP-ABCD2345',
  'estado': estado,
  'centro_id': 1,
  'centro': 'Centro Uno',
  'direccion': 'Calle 1',
  'vacuna_id': 1,
  'vacuna': 'Influenza estacional',
  'franja_id': slot,
  'inicio': '2026-12-08T13:00:00Z',
  'fin': '2026-12-08T13:30:00Z',
  'nombre': 'Rosa Choque',
};

class FakeRepository implements CitizenRepository {
  FakeRepository({this.demo = false});
  final bool demo;
  final keys = <String>[];
  final failures = <CitizenFailure>[];
  Object? catalogError;
  final appointments = <CitizenAppointment>[];

  @override
  bool get isDemo => demo;

  @override
  Future<Catalog> catalog() async {
    if (catalogError != null) throw catalogError!;
    return Catalog.fromJson(_catalogJson());
  }

  @override
  Future<List<Slot>> slots(int centerId, DateTime from, DateTime to) async => [
    Slot(
      id: 100,
      start: DateTime(2026, 12, 8, 9),
      end: DateTime(2026, 12, 8, 9, 30),
      available: 2,
      suspended: false,
    ),
    Slot(
      id: 101,
      start: DateTime(2026, 12, 8, 9, 30),
      end: DateTime(2026, 12, 8, 10),
      available: 0,
      suspended: false,
    ),
  ];

  @override
  Future<List<CitizenAppointment>> myAppointments() async => appointments;

  @override
  Future<CitizenAppointment> reserve(ReservationRequest r) async {
    keys.add(r.key);
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final a = CitizenAppointment.fromJson(_appointmentJson('a1', r.slotId));
    appointments
      ..removeWhere((x) => x.id == a.id)
      ..add(a);
    return a;
  }

  @override
  Future<CitizenAppointment> cancel(String id) async =>
      CitizenAppointment.fromJson(
        _appointmentJson(id, 100, estado: 'cancelada'),
      );

  @override
  Future<CitizenAppointment> reschedule(String id, int slotId) async =>
      CitizenAppointment.fromJson(_appointmentJson(id, slotId));
}

ReservationRequest _request(String key) => ReservationRequest(
  slotId: 100,
  vaccineId: 1,
  person: 'Rosa Choque',
  document: 'CI 1112223',
  key: key,
);

Future<void> _pumpApp(
  WidgetTester tester, {
  required AppStore store,
  CitizenController? citizen,
  String route = '/explorar',
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    VacunaPlusApp(initialRoute: route, store: store, citizen: citizen),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Repositorio conectado', () {
    test('Traduce errores del servidor, de red y de sesión', () async {
      Future<CitizenFailure> failureFor(Object error) async {
        final repo = SupabaseCitizenRepository((_, _) async => throw error);
        try {
          await repo.myAppointments();
        } on CitizenFailure catch (e) {
          return e;
        }
        fail('Debía fallar');
      }

      expect(
        (await failureFor(
          const PostgrestException(message: 'No quedan cupos', code: 'P0001'),
        )).kind,
        FailureKind.rejected,
      );
      expect(
        (await failureFor(
          const PostgrestException(message: 'Inicia sesión', code: '42501'),
        )).kind,
        FailureKind.signIn,
      );
      expect((await failureFor(Exception('socket'))).kind, FailureKind.network);
    });

    test(
      'Un servidor que no responde es un fallo de red, no un éxito',
      () async {
        final repo = SupabaseCitizenRepository(
          (_, _) => Completer<Object?>().future,
          timeout: const Duration(milliseconds: 10),
        );
        await expectLater(
          repo.reserve(_request(newRequestKey())),
          throwsA(
            isA<CitizenFailure>().having(
              (e) => e.kind,
              'kind',
              FailureKind.network,
            ),
          ),
        );
      },
    );

    test('Envía IDs y la clave de idempotencia al servidor', () async {
      late Map<String, dynamic> sent;
      final repo = SupabaseCitizenRepository((fn, params) async {
        sent = {'fn': fn, ...params};
        return _appointmentJson('a1', 100);
      });
      final key = newRequestKey();
      await repo.reserve(_request(key));
      expect(sent['fn'], 'cit_reservar');
      expect(sent['p_franja'], 100);
      expect(sent['p_vacuna'], 1);
      expect(sent['p_clave'], key);
    });

    test('La clave de solicitud es un UUID v4', () {
      final key = newRequestKey();
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(key),
        isTrue,
      );
      expect(newRequestKey(), isNot(key));
    });
  });

  group('Controlador', () {
    test(
      'Sin red no confirma: queda pendiente y se concilia con la misma clave',
      () async {
        final repo = FakeRepository()
          ..failures.add(const CitizenFailure(FailureKind.network, 'Sin red'));
        final c = CitizenController(repo, now: () => _now);
        final first = await c.reserve(_request('k-1'));
        expect(first, isA<BookingUnknown>());
        expect(c.pending?.key, 'k-1');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('citizen_pending_reservation_v1'), isNull);
        final second = await c.reconcilePending();
        expect(second, isA<BookingConfirmed>());
        expect(repo.keys, ['k-1', 'k-1']);
        expect(c.pending, isNull);
        await prefs.setString(
          'citizen_pending_reservation_v1',
          'fixture anterior',
        );
        final restored = CitizenController(repo, now: () => _now);
        await restored.purgeLegacyPending();
        expect(prefs.getString('citizen_pending_reservation_v1'), isNull);
        expect(await restored.reconcilePending(), isNull);
        repo.failures.add(const CitizenFailure(FailureKind.network, 'Sin red'));
        await c.reserve(_request('k-2'));
        c.clearAppointments();
        expect(await c.reconcilePending(), isNull);
      },
    );

    test('Un rechazo del servidor no deja la reserva pendiente', () async {
      final repo = FakeRepository()
        ..failures.add(
          const CitizenFailure(
            FailureKind.rejected,
            'No quedan cupos en esa franja',
          ),
        );
      final c = CitizenController(repo, now: () => _now);
      final r = await c.reserve(_request('k-2'));
      expect(r, isA<BookingRejected>());
      expect(c.pending, isNull);
    });

    test(
      'Sin conexión muestra el catálogo guardado y lo marca como antiguo',
      () async {
        final repo = FakeRepository();
        final c = CitizenController(repo, now: () => _now);
        await c.loadCatalog();
        expect(c.catalogFromCache, isFalse);

        repo.catalogError = const CitizenFailure(
          FailureKind.network,
          'Sin red',
        );
        final offline = CitizenController(repo, now: () => _now);
        await offline.loadCatalog();
        expect(offline.catalogState, LoadState.ready);
        expect(offline.catalogFromCache, isTrue);
        expect(offline.catalog!.centers, hasLength(2));
      },
    );

    test('Sin conexión ni copia guardada muestra error', () async {
      final repo = FakeRepository()
        ..catalogError = const CitizenFailure(FailureKind.network, 'Sin red');
      final c = CitizenController(repo, now: () => _now);
      await c.loadCatalog();
      expect(c.catalogState, LoadState.error);
      expect(c.catalog, isNull);
    });
  });

  group('Repositorio de demostración', () {
    test(
      'Aplica las reglas del servidor: cupo, idempotencia y reprogramación',
      () async {
        final store = AppStore(now: () => _now)..enterAsGuest();
        addTearDown(store.dispose);
        final repo = DemoCitizenRepository(store, capacity: 1);
        final catalog = await repo.catalog();
        final center = catalog.centers.firstWhere((c) => c.vaccines.isNotEmpty);
        final vaccineId = catalog.vaccineIdByName(center.vaccines.first)!;
        final slots = await repo.slots(
          center.id,
          _now,
          _now.add(const Duration(days: 3)),
        );
        final req = ReservationRequest(
          slotId: slots.first.id,
          vaccineId: vaccineId,
          person: 'Rosa Choque',
          document: 'CI 1112223',
          key: 'k',
        );
        final a = await repo.reserve(req);
        final again = await repo.reserve(req);
        expect(again.id, a.id);
        expect(again.repeated, isTrue);
        expect(store.appointments, hasLength(1));

        await expectLater(
          repo.reserve(
            ReservationRequest(
              slotId: slots[1].id,
              vaccineId: vaccineId,
              person: 'Rosa Choque',
              document: 'CI 1112223',
              key: 'otra',
            ),
          ),
          throwsA(
            isA<CitizenFailure>().having(
              (e) => e.message,
              'm',
              contains('vigente'),
            ),
          ),
        );

        final full = (await repo.slots(
          center.id,
          _now,
          _now.add(const Duration(days: 3)),
        )).firstWhere((s) => s.id == slots.first.id);
        expect(full.available, 0);

        final moved = await repo.reschedule(a.id, slots[1].id);
        expect(moved.slotId, slots[1].id);
        final cancelled = await repo.cancel(a.id);
        expect(cancelled.status, AppointmentStatus.cancelled);
        expect(store.appointments, isEmpty);
      },
    );
  });

  group('Pantallas', () {
    testWidgets(
      'Inicio ciudadano: una acción principal y navegación de cuatro destinos',
      (tester) async {
        final store = AppStore(now: () => _now)..enterAsGuest();
        addTearDown(store.dispose);
        await _pumpApp(tester, store: store);
        expect(find.text('Encuentra dónde vacunarte'), findsOneWidget);
        expect(find.text('Buscar dónde vacunarme'), findsOneWidget);
        for (final t in ['Inicio', 'Explorar', 'Mis citas', 'Perfil']) {
          expect(find.text(t), findsWidgets);
        }
        expect(find.textContaining('Modo demostración'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Explorar: lista, filtro por municipio y estado vacío', (
      tester,
    ) async {
      final repo = FakeRepository();
      final store = AppStore(now: () => _now)..enterAsGuest();
      final c = CitizenController(repo, now: () => _now);
      addTearDown(store.dispose);
      await _pumpApp(tester, store: store, citizen: c);
      await _tapText(tester, 'Explorar');
      expect(find.text('2 centros'), findsOneWidget);
      expect(find.text('Centro Uno'), findsOneWidget);
      expect(find.text('Sin vacunación'), findsOneWidget);
      expect(find.text('Por verificar'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<String>),
          matching: find.text('El Alto'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 centro'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'influenza');
      await tester.pumpAndSettle();
      expect(find.text('No encontramos centros'), findsOneWidget);
      await _tapText(tester, 'Quitar filtros');
      expect(find.text('2 centros'), findsOneWidget);
    });

    testWidgets('Ubicación denegada deja seguir buscando a mano', (
      tester,
    ) async {
      final previous = currentLocation;
      addTearDown(() => currentLocation = previous);
      currentLocation = () async => const LocationResult.failed(
        'No diste permiso para usar tu ubicación.',
      );
      final store = AppStore(now: () => _now)..enterAsGuest();
      addTearDown(store.dispose);
      await _pumpApp(
        tester,
        store: store,
        citizen: CitizenController(FakeRepository(), now: () => _now),
      );
      await _tapText(tester, 'Explorar');
      await _tapText(tester, 'Usar mi ubicación');
      expect(find.textContaining('No diste permiso'), findsOneWidget);
      expect(find.text('2 centros'), findsOneWidget);

      currentLocation = () async =>
          const LocationResult.found(LatLng(-16.51, -68.16));
      await _tapText(tester, 'Usar mi ubicación');
      expect(find.textContaining('km en línea recta'), findsWidgets);
    });

    testWidgets('Ficha de centro: datos que faltan se dicen, no se inventan', (
      tester,
    ) async {
      final store = AppStore(now: () => _now)..enterAsGuest();
      addTearDown(store.dispose);
      await _pumpApp(
        tester,
        store: store,
        citizen: CitizenController(FakeRepository(), now: () => _now),
      );
      await _tapText(tester, 'Explorar');
      await _tapText(tester, 'Centro Dos');
      expect(find.text('Sin servicio de vacunación'), findsOneWidget);
      expect(find.text('Reservar cita'), findsNothing);
      expect(
        find.textContaining('no tiene vacunación con cita'),
        findsOneWidget,
      );
      expect(
        find.text('Sin información. Confírmalo con el centro.'),
        findsWidgets,
      );
      expect(
        find.text('Todavía no hay fotos autorizadas de este centro.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'Modo conectado: un invitado debe iniciar sesión para reservar',
      (tester) async {
        final store = AppStore(now: () => _now)..enterAsGuest();
        addTearDown(store.dispose);
        await _pumpApp(
          tester,
          store: store,
          citizen: CitizenController(FakeRepository(), now: () => _now),
        );
        await _tapText(tester, 'Explorar');
        await _tapText(tester, 'Centro Uno');
        await _tapText(tester, 'Reservar cita');
        expect(find.text('Para reservar necesitas una cuenta'), findsOneWidget);
      },
    );

    testWidgets(
      'Sin respuesta del servidor no muestra éxito y verifica con la misma clave',
      (tester) async {
        final repo = FakeRepository()
          ..failures.add(const CitizenFailure(FailureKind.network, 'Sin red'));
        final store = AppStore(now: () => _now);
        addTearDown(store.dispose);
        await store.signIn('ana.torres@example.com', 'salud123');
        await _pumpApp(
          tester,
          store: store,
          citizen: CitizenController(repo, now: () => _now),
          size: const Size(390, 1200),
        );
        await _tapText(tester, 'Explorar');
        await _tapText(tester, 'Centro Uno');
        await _tapText(tester, 'Reservar cita');
        await _tapText(tester, 'Influenza estacional');
        await _tapText(tester, 'Continuar');
        expect(find.textContaining('09:30 · sin cupos'), findsOneWidget);
        await _tapText(tester, '09:00 · 2 cupos');
        await _tapText(tester, 'Continuar');
        await tester.enterText(find.byType(TextFormField).at(1), 'CI 1112223');
        await _tapText(tester, 'Revisar');
        expect(find.text('Cambiar'), findsNWidgets(3));
        await _tapText(tester, 'Confirmar cita');
        expect(find.text('Sin confirmar'), findsOneWidget);
        expect(find.text('Cambiar'), findsNothing);
        expect(find.text('Tu cita está confirmada'), findsNothing);
        await _tapText(tester, 'Verificar');
        expect(find.text('Tu cita está confirmada'), findsOneWidget);
        expect(find.text('VP-ABCD2345'), findsOneWidget);
        expect(repo.keys, hasLength(2));
        expect(repo.keys.toSet(), hasLength(1));
      },
    );

    testWidgets(
      'Demostración completa: reservar, ver en Mis citas y cancelar',
      (tester) async {
        final store = AppStore(now: () => _now)..enterAsGuest();
        addTearDown(store.dispose);
        await _pumpApp(tester, store: store, size: const Size(390, 1400));
        await _tapText(tester, 'Explorar');
        await _tapText(tester, 'Centro San Martín');
        await _tapText(tester, 'Reservar cita');
        await tester.tap(find.byType(RadioListTile<String>).first);
        await tester.pumpAndSettle();
        await _tapText(tester, 'Continuar');
        await tester.tap(find.byType(ChoiceChip).last);
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .byWidgetPredicate(
                (w) =>
                    w is ChoiceChip &&
                    w.onSelected != null &&
                    (w.label as Text).data!.contains('cupos'),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await _tapText(tester, 'Continuar');
        await tester.enterText(find.byType(TextFormField).at(0), 'Julia Paz');
        await tester.enterText(find.byType(TextFormField).at(1), 'CI 9876543');
        await _tapText(tester, 'Revisar');
        await _tapText(tester, 'Confirmar cita');
        expect(find.text('Tu cita está confirmada'), findsOneWidget);
        expect(store.appointments, hasLength(1));

        await _tapText(tester, 'Ver mis citas');
        expect(find.text('Próximas'), findsOneWidget);
        expect(find.text(store.appointments.single.code), findsOneWidget);
        await _tapText(tester, 'Cancelar');
        await _tapText(tester, 'Cancelar cita');
        expect(find.text('Cita cancelada'), findsOneWidget);
        expect(find.text('Cancelada'), findsOneWidget);
        expect(store.appointments, isEmpty);
      },
    );

    testWidgets(
      'Un invitado que abre una ruta del personal vuelve a la vista ciudadana',
      (tester) async {
        final store = AppStore(now: () => _now)..enterAsGuest();
        addTearDown(store.dispose);
        await _pumpApp(tester, store: store, route: '/turnos');
        expect(find.byType(AppointmentsScreen), findsNothing);
        expect(find.byType(CitizenShell), findsOneWidget);
      },
    );

    for (final dark in [false, true]) {
      testWidgets(
        'Inicio y Explorar con texto al 200 % (${dark ? 'oscuro' : 'claro'})',
        (tester) async {
          final store = AppStore(now: () => _now)..enterAsGuest();
          if (dark) store.toggleDarkMode();
          addTearDown(store.dispose);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pumpApp(
            tester,
            store: store,
            citizen: CitizenController(FakeRepository(), now: () => _now),
            size: const Size(390, 3000),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Explorar').last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Inicio ciudadano cumple las pautas de accesibilidad', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final store = AppStore(now: () => _now)..enterAsGuest();
      addTearDown(store.dispose);
      await _pumpApp(
        tester,
        store: store,
        citizen: CitizenController(FakeRepository(), now: () => _now),
        size: const Size(390, 1400),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    test('Validaciones del formulario de la persona', () {
      expect(validatePerson('María José Quispe'), isNull);
      expect(validatePerson('Ñusta'), isNull);
      expect(validatePerson("O'Brien"), isNull);
      expect(validatePerson('A'), isNotNull);
      expect(validatePerson('<script>'), isNotNull);
      expect(validateDocument('CI 1234567'), isNull);
      expect(validateDocument('1234'), isNotNull);
      expect(validateDocument('CI 123;drop'), isNotNull);
    });
  });
}
