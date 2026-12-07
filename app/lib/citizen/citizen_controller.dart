import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'citizen_repository.dart';
import 'models.dart';

enum LoadState { idle, loading, ready, error }

sealed class BookingOutcome {
  const BookingOutcome();
}

class BookingConfirmed extends BookingOutcome {
  const BookingConfirmed(this.appointment);
  final CitizenAppointment appointment;
}

class BookingRejected extends BookingOutcome {
  const BookingRejected(this.message, {this.needsSignIn = false});
  final String message;
  final bool needsSignIn;
}

class BookingUnknown extends BookingOutcome {
  const BookingUnknown(this.message);
  final String message;
}

class CitizenController extends ChangeNotifier {
  CitizenController(this.repository, {DateTime Function()? now})
    : now = now ?? DateTime.now;

  final CitizenRepository repository;
  final DateTime Function() now;

  static const _catalogKey = 'citizen_catalog_v1';
  static const _pendingKey = 'citizen_pending_reservation_v1';

  Catalog? catalog;
  LoadState catalogState = LoadState.idle;
  bool catalogFromCache = false;
  String? catalogError;

  List<CitizenAppointment>? appointments;
  LoadState appointmentsState = LoadState.idle;
  String? appointmentsError;
  bool appointmentsNeedSignIn = false;

  ReservationRequest? pending;
  bool _disposed = false;
  int _sessionGeneration = 0;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> loadCatalog({bool force = false}) async {
    if (catalogState == LoadState.loading) return;
    if (!force && catalogState == LoadState.ready && !catalogFromCache) return;
    catalogState = LoadState.loading;
    catalogError = null;
    _notify();
    try {
      catalog = await repository.catalog();
      catalogFromCache = false;
      catalogState = LoadState.ready;
      if (!repository.isDemo) await _saveCatalog(catalog!);
    } on CitizenFailure catch (e) {
      final cached = repository.isDemo ? null : await _readCatalog();
      if (cached != null) {
        catalog = cached;
        catalogFromCache = true;
        catalogState = LoadState.ready;
      } else {
        catalogState = LoadState.error;
      }
      catalogError = e.kind == FailureKind.network
          ? 'Sin conexión'
          : 'No se pudo cargar la información';
    }
    _notify();
  }

  Future<void> _saveCatalog(Catalog c) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_catalogKey, jsonEncode(c.toJson()));
    } catch (_) {}
  }

  Future<Catalog?> _readCatalog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_catalogKey);
      if (raw == null) return null;
      return Catalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> loadAppointments() async {
    final generation = _sessionGeneration;
    appointmentsState = LoadState.loading;
    appointmentsError = null;
    appointmentsNeedSignIn = false;
    _notify();
    try {
      await reconcilePending();
      if (generation != _sessionGeneration || _disposed) return;
      final result = await repository.myAppointments();
      if (generation != _sessionGeneration || _disposed) return;
      appointments = result;
      appointmentsState = LoadState.ready;
    } on CitizenFailure catch (e) {
      if (generation != _sessionGeneration || _disposed) return;
      appointmentsState = LoadState.error;
      appointmentsNeedSignIn = e.kind == FailureKind.signIn;
      appointmentsError = e.kind == FailureKind.network
          ? 'Sin conexión. Tus citas se consultan en el servidor; vuelve a intentarlo cuando tengas internet.'
          : e.message;
    }
    _notify();
  }

  void clearAppointments() {
    _sessionGeneration++;
    pending = null;
    appointmentsError = null;
    appointmentsNeedSignIn = false;
    appointments = null;
    appointmentsState = LoadState.idle;
    _notify();
  }

  CitizenAppointment? get nextAppointment {
    final list = appointments?.where((a) => a.upcomingAt(now())).toList()
      ?..sort((a, b) => a.start.compareTo(b.start));
    return list == null || list.isEmpty ? null : list.first;
  }

  Future<void> purgeLegacyPending() async {
    if (repository.isDemo) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingKey);
    } catch (_) {}
  }

  Future<BookingOutcome?> reconcilePending() async {
    final r = pending;
    if (r == null) return null;
    return reserve(r);
  }

  Future<BookingOutcome> reserve(ReservationRequest request) async {
    final generation = _sessionGeneration;
    pending = request;
    _notify();
    try {
      final a = await repository.reserve(request);
      if (generation != _sessionGeneration || _disposed) {
        return const BookingUnknown(
          'La sesión cambió. Consulta tus citas en el servidor.',
        );
      }
      pending = null;
      _upsert(a);
      _notify();
      return BookingConfirmed(a);
    } on CitizenFailure catch (e) {
      if (generation != _sessionGeneration || _disposed) {
        return const BookingUnknown(
          'La sesión cambió. Consulta tus citas en el servidor.',
        );
      }
      if (e.kind == FailureKind.network || e.kind == FailureKind.unknown) {
        _notify();
        return BookingUnknown(e.message);
      }
      pending = null;
      _notify();
      return BookingRejected(
        e.message,
        needsSignIn: e.kind == FailureKind.signIn,
      );
    }
  }

  Future<CitizenAppointment> cancel(String id) async {
    final generation = _sessionGeneration;
    final a = await repository.cancel(id);
    if (generation != _sessionGeneration || _disposed) {
      throw const CitizenFailure(FailureKind.signIn, 'La sesión cambió.');
    }
    _upsert(a);
    _notify();
    return a;
  }

  Future<CitizenAppointment> reschedule(String id, int slotId) async {
    final generation = _sessionGeneration;
    final a = await repository.reschedule(id, slotId);
    if (generation != _sessionGeneration || _disposed) {
      throw const CitizenFailure(FailureKind.signIn, 'La sesión cambió.');
    }
    _upsert(a);
    _notify();
    return a;
  }

  void _upsert(CitizenAppointment a) {
    final list = [...?appointments];
    final i = list.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      list[i] = a;
    } else {
      list.insert(0, a);
    }
    appointments = list;
    if (appointmentsState == LoadState.idle)
      appointmentsState = LoadState.ready;
  }
}

class CitizenScope extends InheritedNotifier<CitizenController> {
  const CitizenScope({
    super.key,
    required CitizenController controller,
    required super.child,
  }) : super(notifier: controller);

  static CitizenController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CitizenScope>()!.notifier!;

  static CitizenController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CitizenScope>()?.notifier;
}
