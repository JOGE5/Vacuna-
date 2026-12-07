import 'package:flutter/material.dart';
import '../core/app_store.dart';
import '../core/esquema_vacunacion.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';
import '../widgets/page_shell.dart';

/// Esquema de vacunación como dato editable. Lo que aquí se cambia es lo que
/// el registro de dosis bloquea o advierte, sin recompilar nada.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});
  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final esquema = s.esquema;
    return PageShell(
      title: 'Esquema de vacunación',
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Notice(
            'Valores provisionales de maqueta. El esquema vigente del PAI no '
            'está publicado en línea y está pedido por carta al SEDES La Paz: '
            'hasta entonces estas reglas no son normativa verificada.',
            warning: true,
          ),
          const Text(
            'Cada fila define qué exige una dosis. Al registrar una '
            'vacunación, la edad y el intervalo se comprueban contra esto.',
          ),
          gap,
          ...esquema.vacunas.map((vacuna) {
            final filas = esquema.para(vacuna);
            return Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(vacuna, Icons.vaccines_outlined),
                  ...filas.map(
                    (r) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(r.etiqueta),
                      subtitle: Text(
                        _resumen(r),
                        style: context.vpText.bodySmall,
                      ),
                      trailing: IconButton(
                        icon: Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Editar ${r.etiqueta} de $vacuna',
                        onPressed: () => _editar(context, s, r),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  String _resumen(ReglaDosis r) {
    final partes = <String>[
      // «Desde el nacimiento» solo informa cuando es lo único que condiciona
      // la dosis; junto a un intervalo es ruido.
      if (r.edadMinimaDias > 0) 'Desde ${textoEdad(r.edadMinimaDias)}',
      if (r.edadMaximaDias != null) 'hasta ${textoEdad(r.edadMaximaDias!)}',
      if (r.intervaloMinimoDias != null)
        '${r.intervaloMinimoDias} días desde la dosis anterior',
      if (r.vigenciaDias != null) 'se repite cada ${r.vigenciaDias} días',
    ];
    return partes.isEmpty ? 'Sin condiciones' : partes.join(' · ');
  }

  Future<void> _editar(
    BuildContext context,
    AppStore s,
    ReglaDosis regla,
  ) async {
    final datos = await _dialogoRegla(context, regla);
    if (datos == null) return;
    s.actualizarRegla(
      regla,
      etiqueta: datos.etiqueta,
      edadMinimaDias: datos.edadMinima,
      edadMaximaDias: datos.edadMaxima,
      intervaloMinimoDias: datos.intervalo,
      vigenciaDias: datos.vigencia,
    );
    if (mounted) setState(() {});
  }
}

class _DatosRegla {
  _DatosRegla(
    this.etiqueta,
    this.edadMinima,
    this.edadMaxima,
    this.intervalo,
    this.vigencia,
  );
  final String etiqueta;
  final int edadMinima;
  final int? edadMaxima, intervalo, vigencia;
}

/// Diálogo propio en vez del compartido: aquí los campos numéricos pueden
/// quedar vacíos, y vacío significa «sin límite», no «falta un dato».
Future<_DatosRegla?> _dialogoRegla(
  BuildContext context,
  ReglaDosis regla,
) async {
  final key = GlobalKey<FormState>();
  var cerrando = false;
  final etiqueta = TextEditingController(text: regla.etiqueta);
  final minima = TextEditingController(text: '${regla.edadMinimaDias}');
  final maxima = TextEditingController(
    text: regla.edadMaximaDias?.toString() ?? '',
  );
  final intervalo = TextEditingController(
    text: regla.intervaloMinimoDias?.toString() ?? '',
  );
  final vigencia = TextEditingController(
    text: regla.vigenciaDias?.toString() ?? '',
  );
  String? entero(String? v, {required bool obligatorio}) {
    final texto = v?.trim() ?? '';
    if (texto.isEmpty) return obligatorio ? 'Este campo es obligatorio' : null;
    final n = int.tryParse(texto);
    if (n == null || n < 0) return 'Introduce un número de días (0 o más)';
    return null;
  }

  final resultado = await showDialog<_DatosRegla>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('${regla.etiqueta} · ${regla.vacuna}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Form(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InputField(
                  'Etiqueta',
                  etiqueta,
                  maxLength: 30,
                  capitalization: TextCapitalization.sentences,
                  validator: (v) => (v?.trim().isEmpty ?? true)
                      ? 'Este campo es obligatorio'
                      : null,
                ),
                InputField(
                  'Edad mínima (días)',
                  minima,
                  keyboard: TextInputType.number,
                  formatters: Formatos.digitos,
                  maxLength: 5,
                  validator: (v) => entero(v, obligatorio: true),
                ),
                InputField(
                  'Edad máxima (días, vacío = sin límite)',
                  maxima,
                  keyboard: TextInputType.number,
                  formatters: Formatos.digitos,
                  maxLength: 5,
                  validator: (v) => entero(v, obligatorio: false),
                ),
                InputField(
                  'Intervalo mínimo (días, vacío = no aplica)',
                  intervalo,
                  keyboard: TextInputType.number,
                  formatters: Formatos.digitos,
                  maxLength: 5,
                  validator: (v) => entero(v, obligatorio: false),
                ),
                InputField(
                  'Se repite cada (días, vacío = dosis única)',
                  vigencia,
                  keyboard: TextInputType.number,
                  formatters: Formatos.digitos,
                  maxLength: 5,
                  validator: (v) => entero(v, obligatorio: false),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            if (cerrando || !key.currentState!.validate()) return;
            cerrando = true;
            Navigator.pop(
              c,
              _DatosRegla(
                etiqueta.text.trim(),
                int.parse(minima.text.trim()),
                int.tryParse(maxima.text.trim()),
                int.tryParse(intervalo.text.trim()),
                int.tryParse(vigencia.text.trim()),
              ),
            );
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 300));
  for (final c in [etiqueta, minima, maxima, intervalo, vigencia]) {
    c.dispose();
  }
  return resultado;
}
