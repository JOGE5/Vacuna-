import 'dart:convert';
import 'dart:io';

import 'package:flutter_application_1/core/operational_forecast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> payload;

  setUp(() {
    payload =
        jsonDecode(
              File(
                'test/fixtures/forecast_v1_available.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
  });

  OperationalForecast decode({
    String site = 'sede-fixture',
    int horizon = 1,
    DateTime? now,
  }) => OperationalForecast.decode(
    jsonEncode(payload),
    siteId: site,
    seriesId: 'bcg-applied',
    targetDate: '2030-01-05',
    horizon: horizon,
    now: now ?? DateTime.utc(2030, 1, 4, 12),
  );

  test('Lee la respuesta privada producida por Python', () {
    final forecast = decode();
    expect(forecast.status, ForecastReadStatus.available);
    expect(forecast.dosesOrPeople, 120);
    expect(forecast.unit, 'doses');
    expect(forecast.validUntil, DateTime.utc(2030, 1, 5, 11));
    expect(
      decode(now: DateTime.utc(2030, 1, 5, 11)).status,
      ForecastReadStatus.stale,
    );
  });

  test('Protege alcance, horizonte y versión', () {
    expect(() => decode(site: 'otra-sede'), throwsFormatException);
    expect(() => decode(horizon: 7), throwsFormatException);
    payload['schema_version'] = '2.0';
    expect(() => decode(), throwsFormatException);
  });

  test('Mantiene ausencia y simulación sin métricas operativas', () {
    payload['status'] = 'unavailable';
    expect(() => decode(), throwsFormatException);
    payload.remove('prediction');
    expect(decode().status, ForecastReadStatus.unavailable);
    expect(decode().dosesOrPeople, isNull);
    payload['status'] = 'available';
    payload['kind'] = 'synthetic';
    expect(() => decode(), throwsFormatException);
  });
}
