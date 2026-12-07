import 'dart:io';

import 'package:flutter_application_1/citizen/citizen_repository.dart';
import 'package:flutter_application_1/citizen/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, SupabaseClient;

// Requiere `npx supabase db reset` (datos de seed.sql) y:
//   SUPABASE_LOCAL_URL=http://127.0.0.1:54321 SUPABASE_LOCAL_KEY=<publishable o anon>
//   flutter test test/citizen_supabase_integration_test.dart

final _url = Platform.environment['SUPABASE_LOCAL_URL'];
final _key = Platform.environment['SUPABASE_LOCAL_KEY'];
final _local = [
  'localhost',
  '127.0.0.1',
].contains(Uri.tryParse(_url ?? '')?.host);
final _skip = !_local || _key == null
    ? 'Define SUPABASE_LOCAL_URL y SUPABASE_LOCAL_KEY para probar contra Supabase local'
    : null;

SupabaseClient _client() => SupabaseClient(
  _url!,
  _key!,
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

Future<SupabaseCitizenRepository> _signedIn(String email) async {
  final client = _client();
  await client.auth.signInWithPassword(email: email, password: 'ciudadano123');
  return SupabaseCitizenRepository.client(client);
}

void main() {
  late SupabaseCitizenRepository anon, ana, beto;
  late Catalog catalog;
  late CitizenCenter center;
  late int vaccineId;
  late List<Slot> slots;

  setUpAll(() async {
    if (_skip != null) return;
    anon = SupabaseCitizenRepository.client(_client());
    ana = await _signedIn('ciudadana.prueba@example.com');
    beto = await _signedIn('ciudadano.prueba@example.com');
    catalog = await anon.catalog();
    center = catalog.centers.firstWhere((c) => c.name == 'Centro Norte');
    vaccineId = catalog.vaccineIdByName(center.vaccines.first)!;
    final today = DateTime.now();
    slots = (await anon.slots(
      center.id,
      today.add(const Duration(days: 1)),
      today.add(const Duration(days: 10)),
    )).where((s) => s.bookable).toList();
  });

  test('Consulta pública sin cuenta: catálogo y franjas', () {
    final testCenters = catalog.centers.where(
      (c) => [
        'Centro Norte',
        'Centro Sur',
        'Centro San Martín',
        'Centro de prueba El Alto',
      ].contains(c.name),
    );
    expect(testCenters.map((c) => c.municipality).toSet(), {
      'La Paz',
      'El Alto',
    });
    expect(
      testCenters.every((c) => c.verification == Verification.testData),
      isTrue,
    );
    expect(slots, isNotEmpty);
  }, skip: _skip);

  test('Sin cuenta no se reserva ni se ven citas', () async {
    await expectLater(anon.myAppointments(), throwsA(isA<CitizenFailure>()));
    await expectLater(
      anon.reserve(
        ReservationRequest(
          slotId: slots.first.id,
          vaccineId: vaccineId,
          person: 'Nadie',
          document: 'CI 1000001',
          key: newRequestKey(),
        ),
      ),
      throwsA(isA<CitizenFailure>()),
    );
  }, skip: _skip);

  test('Reservar, repetir, recuperar, reprogramar y cancelar', () async {
    for (final a in await ana.myAppointments()) {
      if (a.status == AppointmentStatus.confirmed) await ana.cancel(a.id);
    }
    final request = ReservationRequest(
      slotId: slots.first.id,
      vaccineId: vaccineId,
      person: 'María José Quispe',
      document: 'CI 7654321',
      key: newRequestKey(),
    );
    final a = await ana.reserve(request);
    expect(a.status, AppointmentStatus.confirmed);
    expect(a.code, matches(RegExp(r'^VP-[A-Z2-9]{8}$')));

    final again = await ana.reserve(request);
    expect(again.id, a.id);
    expect(again.repeated, isTrue);

    final recovered = await (await _signedIn(
      'ciudadana.prueba@example.com',
    )).myAppointments();
    expect(recovered.map((x) => x.id), contains(a.id));

    expect(
      (await beto.myAppointments()).map((x) => x.id),
      isNot(contains(a.id)),
    );
    await expectLater(
      beto.cancel(a.id),
      throwsA(
        isA<CitizenFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.rejected,
        ),
      ),
    );

    final before = (await anon.slots(
      center.id,
      slots[1].start,
      slots[1].start,
    )).firstWhere((s) => s.id == slots[1].id).available;
    final moved = await ana.reschedule(a.id, slots[1].id);
    expect(moved.slotId, slots[1].id);
    final after = (await anon.slots(
      center.id,
      slots[1].start,
      slots[1].start,
    )).firstWhere((s) => s.id == slots[1].id).available;
    expect(after, before - 1);

    final cancelled = await ana.cancel(a.id);
    expect(cancelled.status, AppointmentStatus.cancelled);
  }, skip: _skip);

  test('Datos manipulados: el servidor los rechaza', () async {
    await expectLater(
      ana.reserve(
        ReservationRequest(
          slotId: slots.first.id,
          vaccineId: vaccineId,
          person: '<script>',
          document: 'CI 7654321',
          key: newRequestKey(),
        ),
      ),
      throwsA(
        isA<CitizenFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.rejected,
        ),
      ),
    );
    await expectLater(
      ana.reserve(
        ReservationRequest(
          slotId: -1,
          vaccineId: vaccineId,
          person: 'Ana Mamani',
          document: 'CI 7654321',
          key: newRequestKey(),
        ),
      ),
      throwsA(isA<CitizenFailure>()),
    );
  }, skip: _skip);
}
