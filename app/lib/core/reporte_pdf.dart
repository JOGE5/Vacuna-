import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/entities.dart';

/// Reporte imprimible de vacunación: portada con cifras, el desglose por edad
/// y sexo, y el detalle de cada dosis. Sin dependencias de plataforma, así que
/// el mismo código sirve en la web y en Android.
class ReportePdf {
  ReportePdf({
    required this.rows,
    required this.filtros,
    required this.emitido,
    required this.bandas,
    required this.mujeres,
    required this.hombres,
  });

  final List<Vaccination> rows;
  final String filtros;
  final DateTime emitido;
  final List<String> bandas;
  final List<int> mujeres, hombres;

  static const _verde = PdfColor.fromInt(0xFF136F40);
  static const _tinta = PdfColor.fromInt(0xFF123D30);
  static const _serieB = PdfColor.fromInt(0xFF6B4FA8);
  static const _suave = PdfColor.fromInt(0xFF5F6A69);

  String _fecha(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<Uint8List> construir() async {
    final doc = pw.Document();
    final personas = rows.map((v) => v.patient).toSet().length;
    final campanas = rows
        .map((v) => v.campaign?.name)
        .whereType<String>()
        .toSet()
        .length;
    final tope = [
      ...mujeres,
      ...hombres,
      1,
    ].reduce((a, b) => a > b ? a : b);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (c) => c.pageNumber == 1
            ? pw.SizedBox()
            : pw.Container(
                alignment: pw.Alignment.centerRight,
                margin: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Text(
                  'VacunaPlus · reporte de vacunación',
                  style: pw.TextStyle(fontSize: 9, color: _suave),
                ),
              ),
        footer: (c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Emitido el ${_fecha(emitido)}',
              style: pw.TextStyle(fontSize: 9, color: _suave),
            ),
            pw.Text(
              'Página ${c.pageNumber} de ${c.pagesCount}',
              style: pw.TextStyle(fontSize: 9, color: _suave),
            ),
          ],
        ),
        build: (c) => [
          _portada(),
          pw.SizedBox(height: 18),
          _cifras(rows.length, personas, campanas),
          pw.SizedBox(height: 18),
          if (bandas.isNotEmpty) ...[
            _titulo('Personas atendidas por edad y sexo'),
            pw.SizedBox(height: 8),
            _leyenda(),
            pw.SizedBox(height: 10),
            ...List.generate(bandas.length, (i) => _fila(i, tope)),
            pw.SizedBox(height: 18),
          ],
          _titulo('Detalle de dosis aplicadas'),
          pw.SizedBox(height: 8),
          _tabla(),
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _portada() => pw.Container(
    padding: const pw.EdgeInsets.all(16),
    decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE6F4EC)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'VacunaPlus',
          style: pw.TextStyle(
            fontSize: 22,
            fontWeight: pw.FontWeight.bold,
            color: _verde,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          'Reporte de vacunación',
          style: pw.TextStyle(fontSize: 14, color: _tinta),
        ),
        pw.SizedBox(height: 8),
        pw.Text(filtros, style: pw.TextStyle(fontSize: 10, color: _suave)),
      ],
    ),
  );

  pw.Widget _titulo(String texto) => pw.Text(
    texto,
    style: pw.TextStyle(
      fontSize: 13,
      fontWeight: pw.FontWeight.bold,
      color: _tinta,
    ),
  );

  pw.Widget _cifras(int dosis, int personas, int campanas) => pw.Row(
    children: [
      _cifra('$dosis', 'Dosis aplicadas'),
      pw.SizedBox(width: 10),
      _cifra('$personas', 'Personas atendidas'),
      pw.SizedBox(width: 10),
      _cifra('$campanas', 'Campañas'),
    ],
  );

  pw.Widget _cifra(String valor, String etiqueta) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: const PdfColor.fromInt(0xFFDDE5E1)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            valor,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
              color: _verde,
            ),
          ),
          pw.Text(etiqueta, style: pw.TextStyle(fontSize: 9, color: _suave)),
        ],
      ),
    ),
  );

  pw.Widget _leyenda() => pw.Row(
    children: [
      _marca(_verde, 'Mujeres'),
      pw.SizedBox(width: 14),
      _marca(_serieB, 'Hombres'),
    ],
  );

  pw.Widget _marca(PdfColor color, String texto) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(width: 8, height: 8, color: color),
      pw.SizedBox(width: 5),
      pw.Text(texto, style: pw.TextStyle(fontSize: 9, color: _suave)),
    ],
  );

  pw.Widget _fila(int i, int tope) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 7),
    child: pw.Row(
      children: [
        pw.SizedBox(
          width: 64,
          child: pw.Text(
            bandas[i],
            style: pw.TextStyle(fontSize: 9, color: _suave),
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            children: [
              _barra(mujeres[i], tope, _verde),
              pw.SizedBox(height: 2),
              _barra(hombres[i], tope, _serieB),
            ],
          ),
        ),
      ],
    ),
  );

  pw.Widget _barra(int valor, int tope, PdfColor color) => pw.Row(
    children: [
      pw.Container(
        height: 9,
        width: valor == 0 ? 1 : (360 * valor / tope).clamp(2, 360).toDouble(),
        color: color,
      ),
      pw.SizedBox(width: 5),
      pw.Text('$valor', style: pw.TextStyle(fontSize: 8, color: _suave)),
    ],
  );

  pw.Widget _tabla() => pw.TableHelper.fromTextArray(
    headers: const [
      'Fecha',
      'Persona',
      'Documento',
      'Vacuna',
      'Dosis',
      'Lote',
      'Centro',
      'Responsable',
    ],
    data: [
      for (final v in rows)
        [
          _fecha(v.date),
          '${v.patient.first} ${v.patient.last}',
          v.patient.document,
          v.vaccine,
          v.dose,
          v.lot,
          v.center,
          v.responsible,
        ],
    ],
    headerStyle: pw.TextStyle(
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    ),
    headerDecoration: const pw.BoxDecoration(color: _verde),
    cellStyle: const pw.TextStyle(fontSize: 8),
    cellHeight: 16,
    rowDecoration: const pw.BoxDecoration(
      border: pw.Border(
        bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE5E1), width: .5),
      ),
    ),
  );
}
