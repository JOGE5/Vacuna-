import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_store.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';

class VaccinationHistoryScreen extends StatefulWidget {
  const VaccinationHistoryScreen({super.key});
  @override
  State<VaccinationHistoryScreen> createState() =>
      _VaccinationHistoryScreenState();
}

class _VaccinationHistoryScreenState extends State<VaccinationHistoryScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context), p = s.selectedPatient!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final list = s.vaccinations.where(
      (v) =>
          v.patient == p &&
          '${v.vaccine} ${v.center}'.toLowerCase().contains(
            query.toLowerCase(),
          ),
    );
    final appointments =
        s.vaccinations
            .where(
              (v) =>
                  v.patient == p && v.next != null && !v.next!.isBefore(today),
            )
            .toList()
          ..sort((a, b) => a.next!.compareTo(b.next!));
    final text =
        'VacunaPlus · ${p.name} · ${p.document}\n${list.map((v) => '${v.vaccine} · ${v.dose} · ${shortDate(v.date)} · ${v.lot} · ${v.center}').join('\n')}';
    return PageShell(
      title: 'Historial',
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SearchBox('Buscar vacuna o centro', (v) => setState(() => query = v)),
          Panel(
            child: Row(
              children: [
                const CircleMark(icon: Icons.person_outline, size: 50),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        p.document,
                        style: TextStyle(color: context.vp.textMuted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.badge_outlined, color: context.vp.brand),
              ],
            ),
          ),
          if (appointments.isNotEmpty)
            Notice(
              'Próxima cita: ${shortDate(appointments.first.next!)} · ${appointments.first.center}',
            ),
          const Text(
            'Historial de vacunación',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          gap,
          ...list.map(
            (v) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 12, right: 10),
                  child: Icon(Icons.check_circle, color: context.vp.brand),
                ),
                Expanded(
                  child: Panel(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CircleMark(icon: Icons.vaccines_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                v.vaccine,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              StatusBadge(v.dose),
                              const SizedBox(height: 6),
                              _detail(
                                Icons.calendar_today_outlined,
                                shortDate(v.date),
                              ),
                              _detail(
                                Icons.inventory_2_outlined,
                                'Lote ${v.lot}',
                              ),
                              _detail(Icons.location_on_outlined, v.center),
                              // Lo que se advirtió al registrar queda a la
                              // vista de quien revise la dosis después.
                              ...v.avisos.map(
                                (a) => Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Notice(a, warning: true),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (list.isEmpty)
            const Notice('No hay vacunaciones para esta búsqueda'),
          const Notice(
            'Consulta las próximas dosis según indicación del personal de salud',
          ),
          Row(
            children: [
              Expanded(
                child: ActionButton(
                  'Ver comprobante',
                  () => showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Comprobante'),
                      content: SingleChildScrollView(
                        child: SelectableText(text),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Cerrar'),
                        ),
                      ],
                    ),
                  ),
                  icon: Icons.description_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ActionButton(
                  'Compartir',
                  () => intentar(
                    context,
                    () => Clipboard.setData(ClipboardData(text: text)),
                    exito: 'Comprobante copiado para compartir',
                    fallo: 'No se pudo copiar el comprobante',
                  ),
                  outlined: true,
                  icon: Icons.share_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detail(IconData icon, String text) => Row(
    children: [
      Icon(icon, size: 16, color: context.vp.textMuted),
      const SizedBox(width: 4),
      Flexible(
        child: Text(text, style: TextStyle(color: context.vp.textMuted)),
      ),
    ],
  );
}
