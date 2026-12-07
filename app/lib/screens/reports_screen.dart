import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_store.dart';
import '../core/descargas.dart';
import '../core/reporte_pdf.dart';
import '../models/entities.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';
import '../widgets/page_shell.dart';
import '../widgets/charts.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String period = 'Período', campaign = 'Campaña', center = 'Centro';
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final now = DateTime.now();
    final rows = s.vaccinations
        .where(
          (v) =>
              (period != 'Este mes' ||
                  v.date.year == now.year && v.date.month == now.month) &&
              (center == 'Centro' || v.center == center) &&
              (campaign == 'Campaña' || v.campaign?.name == campaign),
        )
        .toList();
    final people = rows
        .map((v) => v.patient)
        .toSet()
        .where((p) => p.birth != null);
    const bands = [
      'Menor de 20',
      '20 a 39',
      '40 a 59',
      '60 a 69',
      '70 a 79',
      '80 o más',
    ];
    final women = List.filled(bands.length, 0);
    final men = List.filled(bands.length, 0);
    for (final p in people) {
      final b = p.birth!;
      var age = s.now().year - b.year;
      if (s.now().month < b.month ||
          (s.now().month == b.month && s.now().day < b.day))
        age--;
      final i = age < 20
          ? 0
          : age < 40
          ? 1
          : age < 60
          ? 2
          : age < 70
          ? 3
          : age < 80
          ? 4
          : 5;
      if (p.sex == 'Masculino') {
        men[i]++;
      } else {
        women[i]++;
      }
    }
    // Las franjas sin nadie no ocupan sitio en una pantalla de celular.
    final shown = [
      for (var i = 0; i < bands.length; i++)
        if (women[i] + men[i] > 0) i,
    ];
    final total = rows.length;
    final campaignCount = rows
        .map((v) => v.campaign)
        .whereType<Campaign>()
        .toSet()
        .length;
    final weeks = List<int>.filled(4, 0);
    final firstDay = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 27));
    for (final v in rows) {
      final day = DateTime(v.date.year, v.date.month, v.date.day);
      final offset = day.difference(firstDay).inDays;
      if (offset >= 0 && offset < 28) weeks[offset ~/ 7]++;
    }
    return PageShell(
      title: 'Reportes',
      back: true,
      navIndex: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resumen de vacunación',
            style: TextStyle(color: context.vp.textMuted, fontSize: 15),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: SelectField(
                  'Período',
                  const ['Período', 'Este mes', 'Todo el historial'],
                  period,
                  (v) => setState(() => period = v!),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: SelectField(
                  'Campaña',
                  ['Campaña', ...s.campaigns.map((e) => e.name)],
                  campaign,
                  (v) => setState(() => campaign = v!),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: SelectField(
                  'Centro',
                  ['Centro', ...s.centers.map((e) => e.name)],
                  center,
                  (v) => setState(() => center = v!),
                ),
              ),
            ],
          ),
          Row(
            children: [
              _stat(
                numberLabel(total),
                'Dosis aplicadas',
                Icons.vaccines_outlined,
              ),
              const SizedBox(width: 8),
              _stat(
                '${rows.map((v) => v.patient).toSet().length}',
                'Personas atendidas',
                Icons.person_outline,
              ),
              const SizedBox(width: 8),
              _stat(
                '$campaignCount',
                'Campañas realizadas',
                Icons.health_and_safety_outlined,
              ),
            ],
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Dosis en las últimas 4 semanas',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text(
                      'Total: ${weeks.fold<int>(0, (a, b) => a + b)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                gap,
                if (weeks.every((n) => n == 0))
                  const Notice('Sin dosis registradas en las últimas 4 semanas')
                else
                  WeeklyBars(values: weeks),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Dosis por vacuna',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text('Total: $total', style: const TextStyle(fontSize: 12)),
                  ],
                ),
                gap,
                ...rows
                    .map((v) => v.vaccine)
                    .toSet()
                    .toList()
                    .asMap()
                    .entries
                    .map((e) {
                      final count = rows
                          .where((v) => v.vaccine == e.value)
                          .length;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 75,
                              child: Text(
                                e.value,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: total == 0
                                    ? 0
                                    : (count / total).clamp(0.0, 1.0),
                                minHeight: 10,
                                color: [
                                  context.vp.text,
                                  context.vp.brand,
                                  const Color(0xFF9BD3BC),
                                ][e.key % 3],
                                backgroundColor: context.vp.surface,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '$count',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      );
                    }),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Llevarse el reporte',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  'Con los filtros aplicados: ${rows.length} dosis.',
                  style: TextStyle(color: context.vp.textMuted, fontSize: 12),
                ),
                gap,
                ActionButton(
                  'Descargar CSV',
                  () => _exportarCsv(context, rows),
                  icon: Icons.table_view_outlined,
                  outlined: true,
                ),
                const SizedBox(height: 8),
                ActionButton(
                  'Reporte en PDF para imprimir',
                  () => _exportarPdf(context, rows, bands, women, men, shown),
                  icon: Icons.picture_as_pdf_outlined,
                ),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Personas atendidas por edad y sexo',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text(
                      'Total: ${women.fold(0, (a, b) => a + b) + men.fold(0, (a, b) => a + b)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                gap,
                if (shown.isEmpty)
                  const Notice('Sin fechas de nacimiento registradas')
                else
                  GroupedBars(
                    categories: [for (final i in shown) bands[i]],
                    seriesA: [for (final i in shown) women[i]],
                    seriesB: [for (final i in shown) men[i]],
                    labelA: 'Mujeres',
                    labelB: 'Hombres',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _filtros =>
      'Período: ${period == 'Período' ? 'Todo el historial' : period} · '
      'Campaña: ${campaign == 'Campaña' ? 'Todas' : campaign} · '
      'Centro: ${center == 'Centro' ? 'Todos' : center}';

  /// Comillas dobles duplicadas: así un nombre con coma no parte la columna.
  String _celda(String valor) => '"${valor.replaceAll('"', '""')}"';

  Future<void> _exportarCsv(
    BuildContext context,
    List<Vaccination> rows,
  ) async {
    final lineas = <String>[
      'Fecha,Persona,Documento,Vacuna,Dosis,Lote,Centro,Responsable',
      for (final v in rows)
        [
          shortDate(v.date),
          '${v.patient.first} ${v.patient.last}',
          v.patient.document,
          v.vaccine,
          v.dose,
          v.lot,
          v.center,
          v.responsible,
        ].map(_celda).join(','),
    ];
    final texto = lineas.join('\r\n');
    // Marca de orden de bytes: sin ella Excel se come los acentos.
    final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(texto)]);
    await intentar(context, () async {
      final listo = await descargarArchivo(
        'vacunaplus-reporte.csv',
        bytes,
        'text/csv',
      );
      if (!context.mounted) return;
      if (listo) {
        toast(context, 'CSV descargado con ${rows.length} dosis');
        return;
      }
      await Clipboard.setData(ClipboardData(text: texto));
      if (context.mounted) {
        toast(
          context,
          'Sin descarga en esta plataforma: copiado al portapapeles',
        );
      }
    }, fallo: 'No se pudo exportar el CSV. Vuelve a intentarlo.');
  }

  Future<void> _exportarPdf(
    BuildContext context,
    List<Vaccination> rows,
    List<String> bands,
    List<int> women,
    List<int> men,
    List<int> shown,
  ) async {
    await intentar(context, () async {
      final bytes = await ReportePdf(
        rows: rows,
        filtros: _filtros,
        emitido: DateTime.now(),
        bandas: [for (final i in shown) bands[i]],
        mujeres: [for (final i in shown) women[i]],
        hombres: [for (final i in shown) men[i]],
      ).construir();
      final listo = await descargarArchivo(
        'vacunaplus-reporte.pdf',
        bytes,
        'application/pdf',
      );
      if (!context.mounted) return;
      toast(
        context,
        listo
            ? 'PDF descargado: ábrelo e imprime con Ctrl+P'
            : 'La descarga de archivos solo está disponible en la versión web',
      );
    }, fallo: 'No se pudo generar el PDF. Vuelve a intentarlo.');
  }

  Widget _stat(String n, String label, IconData icon) => Expanded(
    child: Panel(
      padding: 10,
      child: Column(
        children: [
          CircleMark(icon: icon),
          gap,
          Text(
            n,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 26,
              color: context.vp.brand,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
