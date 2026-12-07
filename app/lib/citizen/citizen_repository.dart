import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

enum FailureKind { network, rejected, signIn, unknown }

class CitizenFailure implements Exception {
  const CitizenFailure(this.kind, this.message);
  final FailureKind kind;
  final String message;
  @override
  String toString() => message;
}

String newRequestKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

abstract class CitizenRepository {
  bool get isDemo;
  Future<Catalog> catalog();
  Future<List<Slot>> slots(int centerId, DateTime from, DateTime to);
  Future<List<CitizenAppointment>> myAppointments();
  Future<CitizenAppointment> reserve(ReservationRequest request);
  Future<CitizenAppointment> cancel(String appointmentId);
  Future<CitizenAppointment> reschedule(String appointmentId, int slotId);
}

typedef CitizenRpc =
    Future<Object?> Function(String function, Map<String, dynamic> params);

class SupabaseCitizenRepository implements CitizenRepository {
  SupabaseCitizenRepository(
    this._rpc, {
    this.timeout = const Duration(seconds: 15),
  });

  factory SupabaseCitizenRepository.client(SupabaseClient client) =>
      SupabaseCitizenRepository(
        (function, params) => client.rpc(function, params: params),
      );

  final CitizenRpc _rpc;
  final Duration timeout;

  @override
  bool get isDemo => false;

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<Object?> _call(
    String fn, [
    Map<String, dynamic> params = const {},
  ]) async {
    try {
      return await _rpc(fn, params).timeout(timeout);
    } on PostgrestException catch (e) {
      if (e.code == '42501' || e.code == 'PGRST301') {
        throw CitizenFailure(FailureKind.signIn, e.message);
      }
      if (e.code != null && RegExp(r'^(P0|22|23)').hasMatch(e.code!)) {
        throw CitizenFailure(FailureKind.rejected, e.message);
      }
      throw CitizenFailure(FailureKind.unknown, e.message);
    } on AuthException catch (e) {
      throw CitizenFailure(FailureKind.signIn, e.message);
    } on TimeoutException {
      throw const CitizenFailure(
        FailureKind.network,
        'El servidor no respondió a tiempo.',
      );
    } on CitizenFailure {
      rethrow;
    } catch (_) {
      throw const CitizenFailure(
        FailureKind.network,
        'Sin conexión con el servidor.',
      );
    }
  }

  Map<String, dynamic> _map(Object? v) => Map<String, dynamic>.from(v as Map);

  @override
  Future<Catalog> catalog() async =>
      Catalog.fromJson(_map(await _call('cit_catalogo')));

  @override
  Future<List<Slot>> slots(int centerId, DateTime from, DateTime to) async {
    final rows = await _call('cit_franjas', {
      'p_centro': centerId,
      'p_desde': _day(from),
      'p_hasta': _day(to),
    });
    return [for (final r in rows as List) Slot.fromJson(_map(r))];
  }

  @override
  Future<List<CitizenAppointment>> myAppointments() async {
    final rows = await _call('cit_mis_citas');
    return [for (final r in rows as List) CitizenAppointment.fromJson(_map(r))];
  }

  @override
  Future<CitizenAppointment> reserve(ReservationRequest request) async =>
      CitizenAppointment.fromJson(
        _map(await _call('cit_reservar', request.toRpc())),
      );

  @override
  Future<CitizenAppointment> cancel(String appointmentId) async =>
      CitizenAppointment.fromJson(
        _map(await _call('cit_cancelar', {'p_cita': appointmentId})),
      );

  @override
  Future<CitizenAppointment> reschedule(
    String appointmentId,
    int slotId,
  ) async => CitizenAppointment.fromJson(
    _map(
      await _call('cit_reprogramar', {
        'p_cita': appointmentId,
        'p_franja': slotId,
      }),
    ),
  );
}
