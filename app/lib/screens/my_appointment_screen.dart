import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_store.dart';
import '../core/theme.dart';
import '../widgets/centers_map.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';

class MyAppointmentScreen extends StatelessWidget {
  const MyAppointmentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final appointment = store.myAppointment;
    return PageShell(
      title: 'Mi turno',
      back: true,
      child: appointment == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Panel(
                  child: Column(
                    children: [
                      CircleMark(icon: Icons.event_note_outlined, size: 58),
                      SizedBox(height: 12),
                      Text(
                        'Aún no tienes un turno en esta sesión',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: ink,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Explora los centros y reserva una fecha disponible.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                ActionButton(
                  'Explorar centros',
                  () => Navigator.pushNamedAndRemoveUntil(
                    context,
                    '/explorar',
                    (_) => false,
                  ),
                  icon: Icons.location_on_outlined,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Notice(
                  'Demostración: este turno se conserva solo mientras la app '
                  'permanece abierta. Aún no se sincroniza con Supabase.',
                ),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleMark(
                            icon: Icons.confirmation_number_outlined,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Código de reserva',
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                                Text(
                                  appointment.code,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(
                            appointment.attended
                                ? 'Atendido'
                                : appointment.slot.isBefore(store.now())
                                ? 'Hora pasada'
                                : 'Reservado',
                          ),
                        ],
                      ),
                      const Divider(height: 28),
                      _Detail(Icons.person_outline, appointment.name),
                      _Detail(Icons.vaccines_outlined, appointment.vaccine),
                      _Detail(
                        Icons.calendar_today_outlined,
                        '${shortDate(appointment.slot)} · '
                        '${appointment.slot.hour.toString().padLeft(2, '0')}:'
                        '${appointment.slot.minute.toString().padLeft(2, '0')}',
                      ),
                      _Detail(Icons.location_on_outlined, appointment.center),
                    ],
                  ),
                ),
                ActionButton(
                  'Copiar comprobante',
                  () => intentar(
                    context,
                    () => Clipboard.setData(
                      ClipboardData(text: appointment.summary),
                    ),
                    exito: 'Comprobante copiado',
                    fallo: 'No se pudo copiar el comprobante',
                  ),
                  icon: Icons.copy_outlined,
                ),
                gap,
                ActionButton(
                  'Ver punto de vacunación',
                  () {
                    final centers = store.centers.where(
                      (center) => center.name == appointment.center,
                    );
                    if (centers.isNotEmpty) {
                      showCenterSheet(context, store, centers.first);
                    }
                  },
                  icon: Icons.map_outlined,
                  outlined: true,
                ),
              ],
            ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.icon, this.value);

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Icon(icon, size: 19, color: green),
        const SizedBox(width: 10),
        Expanded(
          child: Text(value, style: const TextStyle(color: ink)),
        ),
      ],
    ),
  );
}
