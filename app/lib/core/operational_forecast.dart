import 'dart:convert';

enum ForecastReadStatus {
  available('available'),
  unavailable('unavailable'),
  stale('stale'),
  invalidRequest('invalid_request'),
  unauthenticated('unauthenticated'),
  forbidden('forbidden'),
  notFound('not_found'),
  methodNotAllowed('method_not_allowed'),
  error('error');

  const ForecastReadStatus(this.wire);
  final String wire;
}

/// Decodes the private endpoint. Synthetic replay has a separate data type.
class OperationalForecast {
  const OperationalForecast._(
    this.status, {
    this.dosesOrPeople,
    this.metric,
    this.unit,
    this.cutoff,
    this.validUntil,
    this.modelVersion,
  });

  final ForecastReadStatus status;
  final num? dosesOrPeople;
  final String? metric, unit, modelVersion;
  final DateTime? cutoff, validUntil;

  factory OperationalForecast.decode(
    String json, {
    required String siteId,
    required String seriesId,
    required String targetDate,
    required int horizon,
    required DateTime now,
  }) {
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic> ||
        decoded['schema_version'] != '1.0') {
      throw const FormatException('Versión de pronóstico incompatible');
    }
    final status = ForecastReadStatus.values
        .where((status) => status.wire == decoded['status'])
        .firstOrNull;
    if (status == null)
      throw const FormatException('Estado de pronóstico inválido');
    if (status != ForecastReadStatus.available) {
      if (decoded.containsKey('prediction')) {
        throw const FormatException('Estado sin pronóstico contiene un valor');
      }
      return OperationalForecast._(status);
    }
    final scope = decoded['scope'];
    final quality = decoded['quality'];
    if (decoded['kind'] != 'forecast' ||
        decoded['frequency'] != 'daily' ||
        scope is! Map ||
        scope['type'] != 'site' ||
        scope['id'] != siteId ||
        decoded['series_id'] != seriesId ||
        decoded['target_date'] != targetDate ||
        decoded['horizon'] != horizon ||
        horizon < 1 ||
        horizon > 14 ||
        quality is! Map ||
        quality['status'] != 'validated' ||
        quality['interval_available'] != false ||
        !_sha(quality['evidence_sha256']) ||
        !_sha(quality['policy_sha256']) ||
        !_sha(decoded['artifact_sha256'])) {
      throw const FormatException(
        'Alcance o aprobación de pronóstico inválidos',
      );
    }
    const metrics = {
      'applied_doses': 'doses',
      'requested_doses': 'doses',
      'arrivals': 'people',
    };
    final metric = decoded['metric'];
    final unit = decoded['unit'];
    final value = decoded['prediction'];
    final cutoff = _timestamp(decoded['data_cutoff']);
    final origin = _timestamp(decoded['origin_at']);
    final until = _timestamp(decoded['valid_until']);
    final version = decoded['model_version'];
    final source = decoded['source'];
    final originDay = _calendarDate(decoded['origin_date']);
    final targetDay = _calendarDate(targetDate);
    final localOrigin = origin.toUtc().subtract(const Duration(hours: 4));
    if (metric is! String ||
        unit is! String ||
        metrics[metric] != unit ||
        value is! num ||
        !value.isFinite ||
        value < 0 ||
        version is! String ||
        version.isEmpty ||
        source is! String ||
        source.isEmpty ||
        targetDay.difference(originDay).inDays != horizon ||
        originDay.year != localOrigin.year ||
        originDay.month != localOrigin.month ||
        originDay.day != localOrigin.day ||
        origin.isAfter(now) ||
        cutoff.isAfter(origin) ||
        !until.isAfter(origin)) {
      throw const FormatException('Pronóstico validado incoherente');
    }
    if (!until.isAfter(now))
      return const OperationalForecast._(ForecastReadStatus.stale);
    return OperationalForecast._(
      status,
      dosesOrPeople: value,
      metric: metric,
      unit: unit,
      cutoff: cutoff,
      validUntil: until,
      modelVersion: version,
    );
  }

  static bool _sha(dynamic value) =>
      value is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  static DateTime _calendarDate(dynamic value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw const FormatException('Fecha objetivo u origen inválidos');
    }
    final normalized = DateTime.tryParse('${value}T00:00:00Z');
    if (normalized == null || !normalized.toIso8601String().startsWith(value)) {
      throw const FormatException('Fecha objetivo u origen inválidos');
    }
    return normalized;
  }

  static DateTime _timestamp(dynamic value) {
    if (value is! String || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value)) {
      throw const FormatException('La marca requiere zona horaria');
    }
    _calendarDate(value.split('T').first);
    return DateTime.parse(value);
  }
}
