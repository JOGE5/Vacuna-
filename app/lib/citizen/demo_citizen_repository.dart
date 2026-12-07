import '../core/app_store.dart';
import '../models/entities.dart';
import 'citizen_repository.dart';
import 'models.dart';

class DemoCitizenRepository implements CitizenRepository {
  DemoCitizenRepository(this.store, {this.capacity = 4});

  final AppStore store;
  final int capacity;
  final _slots = <int, _DemoSlot>{};
  final _appointments = <String, _DemoAppointment>{};
  final _byKey = <String, String>{};
  int _seq = 0;

  @override
  bool get isDemo => true;

  DateTime get _now => store.now();

  String get _owner => store.isGuest ? 'invitado' : store.currentUser.id;

  int _centerId(VaccinationCenter c) => store.centers.indexOf(c) + 1;
  VaccinationCenter? _center(int id) =>
      id > 0 && id <= store.centers.length ? store.centers[id - 1] : null;

  final _known = <String, int>{};
  int _vaccineId(String name) =>
      _known.putIfAbsent(name, () => _known.length + 1);
  String? _vaccineName(int id) {
    for (final e in _known.entries) {
      if (e.value == id) return e.key;
    }
    return null;
  }

  String _status(Campaign c) {
    final today = DateTime(_now.year, _now.month, _now.day);
    if (today.isBefore(DateTime(c.start.year, c.start.month, c.start.day))) {
      return 'Próxima';
    }
    if (today.isAfter(DateTime(c.end.year, c.end.month, c.end.day))) {
      return 'Finalizada';
    }
    return 'Activa';
  }

  List<String> _vaccinesAt(VaccinationCenter c) =>
      store.availableStocks
          .where((s) => s.center == c.name)
          .map((s) => s.vaccine)
          .toSet()
          .toList()
        ..sort();

  @override
  Future<Catalog> catalog() async {
    final centers = <CitizenCenter>[
      for (final c in store.activeCenters)
        CitizenCenter(
          id: _centerId(c),
          name: c.name,
          address: c.address,
          lat: c.lat,
          lng: c.lng,
          municipality: 'La Paz',
          zone: 'Dato de demostración',
          phone: c.phone,
          hoursText: c.hours,
          verification: Verification.testData,
          offersVaccination: true,
          schedule: [
            for (final d in c.weekdays.toList()..sort())
              OpeningHours(
                d,
                Duration(minutes: c.opensAt),
                Duration(minutes: c.closesAt),
              ),
          ],
          vaccines: _vaccinesAt(c),
        ),
    ];
    final campaigns = <CitizenCampaign>[];
    for (var i = 0; i < store.campaigns.length; i++) {
      final c = store.campaigns[i];
      final center = store.activeCenters.where((x) => x.name == c.center);
      final status = _status(c);
      if (center.isEmpty || status == 'Finalizada') continue;
      campaigns.add(
        CitizenCampaign(
          id: i + 1,
          name: c.name,
          description: c.description,
          vaccineId: _vaccineId(c.vaccine),
          vaccine: c.vaccine,
          population: c.target,
          centerId: _centerId(center.first),
          start: c.start,
          end: c.end,
          status: status,
        ),
      );
    }
    for (final c in centers) {
      for (final v in c.vaccines) {
        _vaccineId(v);
      }
    }
    return Catalog(
      centers: centers,
      campaigns: campaigns,
      content: const [],
      generatedAt: _now,
    );
  }

  _DemoSlot _slot(int centerId, DateTime start) {
    final id =
        centerId * 100000000 +
        start.millisecondsSinceEpoch ~/ 60000 % 100000000;
    return _slots.putIfAbsent(
      id,
      () => _DemoSlot(
        id,
        centerId,
        start,
        start.add(const Duration(minutes: 30)),
        capacity,
      ),
    );
  }

  @override
  Future<List<Slot>> slots(int centerId, DateTime from, DateTime to) async {
    final center = _center(centerId);
    if (center == null || !center.active) return const [];
    final result = <Slot>[];
    for (
      var day = DateTime(from.year, from.month, from.day);
      !day.isAfter(to);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (!center.weekdays.contains(day.weekday)) continue;
      for (var m = center.opensAt; m + 30 <= center.closesAt; m += 30) {
        final start = day.add(Duration(minutes: m));
        if (!start.isAfter(_now)) continue;
        final s = _slot(centerId, start);
        result.add(
          Slot(
            id: s.id,
            start: s.start,
            end: s.end,
            available: s.capacity - s.reserved,
            suspended: false,
          ),
        );
      }
    }
    return result;
  }

  void _requireAccount() {
    if (!store.signedIn) {
      throw const CitizenFailure(
        FailureKind.signIn,
        'Inicia sesión para reservar',
      );
    }
  }

  CitizenAppointment _json(_DemoAppointment a, {bool repeated = false}) {
    final s = _slots[a.slotId]!;
    final c = _center(s.centerId)!;
    return CitizenAppointment(
      id: a.id,
      code: a.code,
      status: a.status,
      centerId: s.centerId,
      center: c.name,
      address: c.address,
      vaccineId: a.vaccineId,
      vaccine: _vaccineName(a.vaccineId) ?? '',
      slotId: s.id,
      start: s.start,
      end: s.end,
      person: a.person,
      repeated: repeated,
    );
  }

  @override
  Future<List<CitizenAppointment>> myAppointments() async {
    _requireAccount();
    final mine = _appointments.values.where((a) => a.owner == _owner).toList()
      ..sort(
        (a, b) => _slots[b.slotId]!.start.compareTo(_slots[a.slotId]!.start),
      );
    return [for (final a in mine) _json(a)];
  }

  @override
  Future<CitizenAppointment> reserve(ReservationRequest r) async {
    _requireAccount();
    final fingerprint =
        '${r.slotId}|${r.vaccineId}|${r.document.trim().toUpperCase()}';
    final previous = _byKey['$_owner|${r.key}'];
    if (previous != null) {
      final a = _appointments[previous]!;
      if (a.fingerprint != fingerprint) {
        throw const CitizenFailure(
          FailureKind.rejected,
          'Esta solicitud ya se usó con otros datos',
        );
      }
      return _json(a, repeated: true);
    }
    final slot = _slots[r.slotId];
    if (slot == null) {
      throw const CitizenFailure(FailureKind.rejected, 'La franja no existe');
    }
    if (!slot.start.isAfter(_now)) {
      throw const CitizenFailure(FailureKind.rejected, 'La franja ya pasó');
    }
    final center = _center(slot.centerId)!;
    final vaccine = _vaccineName(r.vaccineId);
    if (vaccine == null || !_vaccinesAt(center).contains(vaccine)) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'Esa vacuna no está disponible en el centro para ese día',
      );
    }
    if (_appointments.values.any(
      (a) =>
          a.owner == _owner &&
          a.vaccineId == r.vaccineId &&
          a.status == AppointmentStatus.confirmed,
    )) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'Ya tienes una cita vigente para esa vacuna',
      );
    }
    if (slot.reserved >= slot.capacity) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'No quedan cupos en esa franja',
      );
    }
    slot.reserved++;
    final id = 'demo-${++_seq}';
    final code = 'VP-DEMO${_seq.toString().padLeft(3, '0')}';
    final a = _DemoAppointment(
      id,
      code,
      _owner,
      slot.id,
      r.vaccineId,
      r.person.trim(),
      r.document.trim().toUpperCase(),
      fingerprint,
    );
    _appointments[id] = a;
    _byKey['$_owner|${r.key}'] = id;
    store.appointments.add(
      Appointment(code, center.name, slot.start, a.person, a.document, vaccine),
    );
    store.changed();
    return _json(a);
  }

  _DemoAppointment _mine(String id) {
    _requireAccount();
    final a = _appointments[id];
    if (a == null || a.owner != _owner) {
      throw const CitizenFailure(FailureKind.rejected, 'La cita no existe');
    }
    return a;
  }

  void _dropFromStaffList(_DemoAppointment a) {
    store.appointments.removeWhere((x) => x.code == a.code);
  }

  @override
  Future<CitizenAppointment> cancel(String id) async {
    final a = _mine(id);
    if (a.status == AppointmentStatus.cancelled) return _json(a);
    final slot = _slots[a.slotId]!;
    if (!slot.start.isAfter(_now)) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'La hora de la cita ya pasó',
      );
    }
    slot.reserved--;
    a.status = AppointmentStatus.cancelled;
    _dropFromStaffList(a);
    store.changed();
    return _json(a);
  }

  @override
  Future<CitizenAppointment> reschedule(String id, int slotId) async {
    final a = _mine(id);
    if (a.slotId == slotId && a.status == AppointmentStatus.confirmed) {
      return _json(a);
    }
    if (a.status != AppointmentStatus.confirmed) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'Solo se reprograma una cita confirmada',
      );
    }
    final current = _slots[a.slotId]!;
    final next = _slots[slotId];
    if (next == null) {
      throw const CitizenFailure(FailureKind.rejected, 'La franja no existe');
    }
    if (next.centerId != current.centerId) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'Para cambiar de centro, cancela y reserva de nuevo',
      );
    }
    if (!next.start.isAfter(_now)) {
      throw const CitizenFailure(FailureKind.rejected, 'La franja ya pasó');
    }
    if (next.reserved >= next.capacity) {
      throw const CitizenFailure(
        FailureKind.rejected,
        'No quedan cupos en esa franja',
      );
    }
    current.reserved--;
    next.reserved++;
    a.slotId = next.id;
    _dropFromStaffList(a);
    final center = _center(next.centerId)!;
    store.appointments.add(
      Appointment(
        a.code,
        center.name,
        next.start,
        a.person,
        a.document,
        _vaccineName(a.vaccineId) ?? '',
      ),
    );
    store.changed();
    return _json(a);
  }
}

class _DemoSlot {
  _DemoSlot(this.id, this.centerId, this.start, this.end, this.capacity);
  final int id, centerId, capacity;
  final DateTime start, end;
  int reserved = 0;
}

class _DemoAppointment {
  _DemoAppointment(
    this.id,
    this.code,
    this.owner,
    this.slotId,
    this.vaccineId,
    this.person,
    this.document,
    this.fingerprint,
  );
  final String id, code, owner, person, document, fingerprint;
  final int vaccineId;
  int slotId;
  AppointmentStatus status = AppointmentStatus.confirmed;
}
