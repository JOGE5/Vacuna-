import 'dart:math' as math;

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
String _text(Object? v) => (v as String?)?.trim() ?? '';
String? _optional(Object? v) {
  final t = _text(v);
  return t.isEmpty ? null : t;
}

enum Verification {
  verified('verificado', 'Verificado'),
  pending('pendiente', 'Por verificar'),
  testData('dato_prueba', 'Dato de prueba');

  const Verification(this.code, this.label);
  final String code, label;
  static Verification parse(Object? v) =>
      values.firstWhere((e) => e.code == v, orElse: () => testData);
}

class OpeningHours {
  const OpeningHours(this.weekday, this.opens, this.closes);
  final int weekday;
  final Duration opens, closes;

  factory OpeningHours.fromJson(Map<String, dynamic> j) => OpeningHours(
    j['dia'] as int,
    _time(j['apertura'] as String),
    _time(j['cierre'] as String),
  );

  static Duration _time(String hhmm) {
    final p = hhmm.split(':');
    return Duration(hours: int.parse(p[0]), minutes: int.parse(p[1]));
  }

  Map<String, dynamic> toJson() => {
    'dia': weekday,
    'apertura': _fmt(opens),
    'cierre': _fmt(closes),
  };

  static String _fmt(Duration d) =>
      '${d.inHours.toString().padLeft(2, '0')}:'
      '${(d.inMinutes % 60).toString().padLeft(2, '0')}';

  String get label => '${_fmt(opens)}–${_fmt(closes)}';
}

class CenterPhoto {
  const CenterPhoto({
    required this.path,
    required this.description,
    required this.authorizedBy,
    this.license = '',
  });
  final String path, description, authorizedBy, license;

  factory CenterPhoto.fromJson(Map<String, dynamic> j) => CenterPhoto(
    path: _text(j['ruta']),
    description: _text(j['descripcion']),
    authorizedBy: _text(j['autorizada_por']),
    license: _text(j['licencia']),
  );

  Map<String, dynamic> toJson() => {
    'ruta': path,
    'descripcion': description,
    'autorizada_por': authorizedBy,
    'licencia': license,
  };
}

class CitizenCenter {
  const CitizenCenter({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.municipality,
    this.zone,
    this.reference,
    this.phone,
    this.hoursText,
    this.accessibility,
    this.verification = Verification.testData,
    this.sourceUrl,
    this.verifiedOn,
    this.offersVaccination = false,
    this.schedule = const [],
    this.vaccines = const [],
    this.photos = const [],
  });

  final int id;
  final String name, address;
  final double? lat, lng;
  bool get hasLocation => lat != null && lng != null;
  final String? municipality, zone, reference, phone, hoursText, accessibility;
  final Verification verification;
  final String? sourceUrl;
  final DateTime? verifiedOn;
  final bool offersVaccination;
  final List<OpeningHours> schedule;
  final List<String> vaccines;
  final List<CenterPhoto> photos;

  factory CitizenCenter.fromJson(Map<String, dynamic> j) => CitizenCenter(
    id: j['id'] as int,
    name: _text(j['nombre']),
    address: _text(j['direccion']),
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
    municipality: _optional(j['municipio']),
    zone: _optional(j['zona']),
    reference: _optional(j['referencia']),
    phone: _optional(j['telefono']),
    hoursText: _optional(j['horario']),
    accessibility: _optional(j['accesibilidad']),
    verification: Verification.parse(j['estado_verificacion']),
    sourceUrl: _optional(j['fuente_url']),
    verifiedOn: _date(j['fecha_verificacion']),
    offersVaccination: j['ofrece_vacunacion'] == true,
    schedule: [
      for (final h in (j['agenda'] as List? ?? const []))
        OpeningHours.fromJson(h as Map<String, dynamic>),
    ],
    vaccines: [for (final v in (j['vacunas'] as List? ?? const [])) v as String]
      ..sort(),
    photos: [
      for (final p in (j['fotos'] as List? ?? const []))
        CenterPhoto.fromJson(p as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': name,
    'direccion': address,
    'lat': lat,
    'lng': lng,
    'municipio': municipality,
    'zona': zone,
    'referencia': reference,
    'telefono': phone,
    'horario': hoursText,
    'accesibilidad': accessibility,
    'estado_verificacion': verification.code,
    'fuente_url': sourceUrl,
    'fecha_verificacion': verifiedOn?.toIso8601String().substring(0, 10),
    'ofrece_vacunacion': offersVaccination,
    'agenda': [for (final h in schedule) h.toJson()],
    'vacunas': vaccines,
    'fotos': [for (final p in photos) p.toJson()],
  };

  bool isOpenAt(DateTime t) => schedule.any(
    (h) =>
        h.weekday == t.weekday &&
        Duration(hours: t.hour, minutes: t.minute) >= h.opens &&
        Duration(hours: t.hour, minutes: t.minute) < h.closes,
  );

  bool get canBook => offersVaccination && vaccines.isNotEmpty;

  String scheduleLabel() {
    if (schedule.isEmpty) return hoursText ?? '';
    const names = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    final byHours = <String, List<int>>{};
    for (final h in schedule) {
      byHours.putIfAbsent(h.label, () => []).add(h.weekday);
    }
    return byHours.entries
        .map((e) {
          final d = e.value..sort();
          final consecutive = d.last - d.first == d.length - 1;
          final days = d.length > 2 && consecutive
              ? '${names[d.first - 1]} a ${names[d.last - 1].toLowerCase()}'
              : d.map((x) => names[x - 1]).join(', ');
          return '$days · ${e.key}';
        })
        .join('\n');
  }

  double distanceKm(double lat2, double lng2) {
    if (!hasLocation) return double.infinity;
    const r = 6371.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat!), dLng = rad(lng2 - lng!);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat!)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a.toDouble()));
  }
}

class CitizenCampaign {
  const CitizenCampaign({
    required this.id,
    required this.name,
    required this.vaccineId,
    required this.vaccine,
    required this.population,
    required this.centerId,
    required this.start,
    required this.end,
    required this.status,
    this.description = '',
    this.suspensionReason = '',
  });

  final int id, vaccineId, centerId;
  final String name, vaccine, population, status, description, suspensionReason;
  final DateTime start, end;

  bool get suspended => status == 'Suspendida';

  factory CitizenCampaign.fromJson(Map<String, dynamic> j) => CitizenCampaign(
    id: j['id'] as int,
    name: _text(j['nombre']),
    description: _text(j['descripcion']),
    vaccineId: j['vacuna_id'] as int,
    vaccine: _text(j['vacuna']),
    population: _text(j['poblacion_objetivo']),
    centerId: j['centro_id'] as int,
    start: DateTime.parse(j['fecha_inicio'] as String),
    end: DateTime.parse(j['fecha_fin'] as String),
    status: _text(j['estado']),
    suspensionReason: _text(j['motivo_suspension']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': name,
    'descripcion': description,
    'vacuna_id': vaccineId,
    'vacuna': vaccine,
    'poblacion_objetivo': population,
    'centro_id': centerId,
    'fecha_inicio': start.toIso8601String().substring(0, 10),
    'fecha_fin': end.toIso8601String().substring(0, 10),
    'estado': status,
    'motivo_suspension': suspensionReason,
  };
}

class PublicContent {
  const PublicContent({
    required this.topic,
    required this.title,
    required this.body,
    required this.sourceUrl,
    required this.version,
    this.vaccineId,
    this.reviewedOn,
  });
  final int? vaccineId;
  final String topic, title, body, sourceUrl, version;
  final DateTime? reviewedOn;

  factory PublicContent.fromJson(Map<String, dynamic> j) => PublicContent(
    vaccineId: j['vacuna_id'] as int?,
    topic: _text(j['tema']),
    title: _text(j['titulo']),
    body: _text(j['contenido']),
    sourceUrl: _text(j['fuente_url']),
    version: _text(j['version']),
    reviewedOn: _date(j['fecha_revision']),
  );

  Map<String, dynamic> toJson() => {
    'vacuna_id': vaccineId,
    'tema': topic,
    'titulo': title,
    'contenido': body,
    'fuente_url': sourceUrl,
    'version': version,
    'fecha_revision': reviewedOn?.toIso8601String().substring(0, 10),
  };
}

class Catalog {
  const Catalog({
    required this.centers,
    required this.campaigns,
    required this.content,
    required this.generatedAt,
  });
  final List<CitizenCenter> centers;
  final List<CitizenCampaign> campaigns;
  final List<PublicContent> content;
  final DateTime generatedAt;

  factory Catalog.fromJson(Map<String, dynamic> j) => Catalog(
    generatedAt: DateTime.parse(j['generado_en'] as String),
    centers: [
      for (final c in (j['centros'] as List? ?? const []))
        CitizenCenter.fromJson(c as Map<String, dynamic>),
    ],
    campaigns: [
      for (final c in (j['campanas'] as List? ?? const []))
        CitizenCampaign.fromJson(c as Map<String, dynamic>),
    ],
    content: [
      for (final c in (j['contenido'] as List? ?? const []))
        PublicContent.fromJson(c as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'generado_en': generatedAt.toIso8601String(),
    'centros': [for (final c in centers) c.toJson()],
    'campanas': [for (final c in campaigns) c.toJson()],
    'contenido': [for (final c in content) c.toJson()],
  };

  CitizenCenter? center(int id) {
    for (final c in centers) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<CitizenCampaign> campaignsAt(int centerId) =>
      campaigns.where((c) => c.centerId == centerId).toList();

  List<PublicContent> contentFor(int vaccineId) =>
      content.where((c) => c.vaccineId == vaccineId).toList();

  bool get hasTestData =>
      centers.any((c) => c.verification == Verification.testData);

  List<String> get vaccines =>
      {for (final c in centers) ...c.vaccines}.toList()..sort();

  int? vaccineIdByName(String name) {
    for (final c in campaigns) {
      if (c.vaccine == name) return c.vaccineId;
    }
    return null;
  }
}

class Slot {
  const Slot({
    required this.id,
    required this.start,
    required this.end,
    required this.available,
    required this.suspended,
  });
  final int id;
  final DateTime start, end;
  final int available;
  final bool suspended;

  bool get bookable => !suspended && available > 0;

  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
    id: j['id'] as int,
    start: DateTime.parse(j['inicio'] as String).toLocal(),
    end: DateTime.parse(j['fin'] as String).toLocal(),
    available: j['disponibles'] as int,
    suspended: j['estado'] == 'suspendida',
  );
}

enum AppointmentStatus {
  confirmed('confirmada', 'Confirmada'),
  cancelled('cancelada', 'Cancelada'),
  arrived('llegada', 'En el centro'),
  attended('atendida', 'Atendida'),
  noShow('no_asistio', 'No asistió'),
  notVaccinated('no_vacunado', 'Atendida sin vacunar');

  const AppointmentStatus(this.code, this.label);
  final String code, label;
  static AppointmentStatus parse(Object? v) =>
      values.firstWhere((e) => e.code == v, orElse: () => confirmed);
}

class CitizenAppointment {
  const CitizenAppointment({
    required this.id,
    required this.code,
    required this.status,
    required this.centerId,
    required this.center,
    required this.address,
    required this.vaccineId,
    required this.vaccine,
    required this.slotId,
    required this.start,
    required this.end,
    required this.person,
    this.repeated = false,
  });

  final String id, code, center, address, vaccine, person;
  final AppointmentStatus status;
  final int centerId, vaccineId, slotId;
  final DateTime start, end;
  final bool repeated;

  bool upcomingAt(DateTime now) =>
      status == AppointmentStatus.confirmed && start.isAfter(now);

  factory CitizenAppointment.fromJson(Map<String, dynamic> j) =>
      CitizenAppointment(
        id: j['id'] as String,
        code: _text(j['codigo']),
        status: AppointmentStatus.parse(j['estado']),
        centerId: j['centro_id'] as int,
        center: _text(j['centro']),
        address: _text(j['direccion']),
        vaccineId: j['vacuna_id'] as int,
        vaccine: _text(j['vacuna']),
        slotId: j['franja_id'] as int,
        start: DateTime.parse(j['inicio'] as String).toLocal(),
        end: DateTime.parse(j['fin'] as String).toLocal(),
        person: _text(j['nombre']),
        repeated: j['repetida'] == true,
      );
}

class ReservationRequest {
  const ReservationRequest({
    required this.slotId,
    required this.vaccineId,
    required this.person,
    required this.document,
    required this.key,
  });
  final int slotId, vaccineId;
  final String person, document, key;

  Map<String, dynamic> toRpc() => {
    'p_franja': slotId,
    'p_vacuna': vaccineId,
    'p_nombre': person,
    'p_documento': document,
    'p_clave': key,
  };

  Map<String, dynamic> toJson() => {
    'slot': slotId,
    'vaccine': vaccineId,
    'person': person,
    'document': document,
    'key': key,
  };

  factory ReservationRequest.fromJson(Map<String, dynamic> j) =>
      ReservationRequest(
        slotId: j['slot'] as int,
        vaccineId: j['vaccine'] as int,
        person: j['person'] as String,
        document: j['document'] as String,
        key: j['key'] as String,
      );
}
