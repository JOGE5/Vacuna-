import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/core/reporte_pdf.dart';

void main() {
  test('El reporte en PDF se arma con las dosis filtradas', () async {
    final s = AppStore(now: () => DateTime(2026, 11, 30, 17));
    final bytes = await ReportePdf(
      rows: s.vaccinations,
      filtros: 'Período: Todo el historial · Campaña: Todas · Centro: Todos',
      emitido: s.now(),
      bandas: const ['60 a 69', '70 a 79', '80 o más'],
      mujeres: const [16, 20, 4],
      hombres: const [18, 18, 4],
    ).construir();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
    // Copia para revisarlo a ojo; el repo no la guarda.
    final destino = Platform.environment['VACUNAPLUS_PDF_OUT'];
    if (destino != null) await File(destino).writeAsBytes(bytes);
    s.dispose();
  });
}
