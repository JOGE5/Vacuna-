import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_store.dart';
import '../../design_system/design_system.dart';
import '../../widgets/page_shell.dart';
import '../citizen_controller.dart';
import '../citizen_repository.dart';
import '../format.dart';
import '../models.dart';
import 'booking_flow_screen.dart';
import 'citizen_widgets.dart';

class AppointmentsTab extends StatefulWidget {
  const AppointmentsTab({super.key, required this.onExplore});
  final VoidCallback onExplore;
  @override
  State<AppointmentsTab> createState() => _AppointmentsTabState();
}

class _AppointmentsTabState extends State<AppointmentsTab> {
  bool _requested = false;

  bool _hasAccount(AppStore store, CitizenController c) =>
      store.signedIn && (!store.isGuest || c.repository.isDemo);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    final c = CitizenScope.of(context);
    if (!_requested && _hasAccount(store, c)) {
      _requested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) c.loadAppointments();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = CitizenScope.of(context);
    if (!_hasAccount(store, c) || c.appointmentsNeedSignIn) {
      return VpStateView.empty(
        title: 'Inicia sesión para ver tus citas',
        message:
            'Tus citas se guardan en tu cuenta, no en este teléfono. Así las '
            'recuperas aunque cierres la app o cambies de dispositivo.',
        icon: Icons.lock_outline,
        actionLabel: 'Iniciar sesión',
        onAction: () =>
            Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false),
      );
    }
    final list = c.appointments;
    if (list == null) {
      if (c.appointmentsState == LoadState.error) {
        return VpStateView.error(
          message: c.appointmentsError,
          onAction: c.loadAppointments,
        );
      }
      return const VpStateView.loading(title: 'Consultando tus citas…');
    }
    final now = c.now();
    final upcoming = list.where((a) => a.upcomingAt(now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final past = list.where((a) => !a.upcomingAt(now)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PendingReservationNotice(),
        if (c.appointmentsState == LoadState.error)
          Notice(
            c.appointmentsError ?? 'No se pudo actualizar.',
            tone: VpTone.offline,
            action: TextButton(
              onPressed: c.loadAppointments,
              child: const Text('Reintentar'),
            ),
          ),
        if (list.isEmpty)
          VpStateView.empty(
            title: 'Todavía no tienes citas',
            message:
                'Busca un centro y reserva el día y la hora que te queden mejor.',
            icon: VpIcons.appointments,
            actionLabel: 'Buscar dónde vacunarme',
            onAction: widget.onExplore,
          ),
        if (upcoming.isNotEmpty) ...[
          const SectionTitle('Próximas', null),
          for (final a in upcoming) _UpcomingCard(a),
        ],
        if (past.isNotEmpty) ...[
          const SizedBox(height: VpSpace.sm),
          const SectionTitle('Anteriores y canceladas', null),
          for (final a in past) AppointmentSummary(a),
        ],
        const SizedBox(height: VpSpace.sm),
        Center(
          child: TextButton.icon(
            onPressed: c.loadAppointments,
            icon: const Icon(VpIcons.refresh),
            label: const Text('Actualizar'),
          ),
        ),
      ],
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard(this.a);
  final CitizenAppointment a;

  Future<void> _cancel(BuildContext context) async {
    final c = CitizenScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Cancelar la cita?'),
        content: Text(
          '${appointmentWhen(a.start)} en ${a.center}. El cupo quedará libre para otra persona.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Mantener cita'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            style: TextButton.styleFrom(
              foregroundColor: context.vp.danger.icon,
            ),
            child: const Text('Cancelar cita'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await c.cancel(a.id);
      if (context.mounted) _toast(context, 'Cita cancelada');
    } on CitizenFailure catch (e) {
      if (context.mounted) {
        _toast(
          context,
          e.kind == FailureKind.network
              ? 'Sin conexión: la cita no se canceló. Vuelve a intentarlo.'
              : e.message,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                appointmentWhen(a.start),
                style: context.vpText.titleSmall,
              ),
            ),
            StatusBadge(a.status.label, tone: toneFor(a.status)),
          ],
        ),
        const SizedBox(height: VpSpace.xs),
        VpInfoRow(
          icon: VpIcons.center,
          label: 'Centro',
          value: '${a.center} · ${a.address}',
        ),
        VpInfoRow(icon: VpIcons.vaccine, label: 'Vacuna', value: a.vaccine),
        VpInfoRow(icon: VpIcons.profile, label: 'Persona', value: a.person),
        Row(
          children: [
            Expanded(
              child: VpInfoRow(
                icon: Icons.confirmation_number_outlined,
                label: 'Código',
                value: a.code,
              ),
            ),
            IconButton(
              tooltip: 'Copiar código',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: a.code));
                if (context.mounted) _toast(context, 'Código copiado');
              },
              icon: const Icon(Icons.copy),
            ),
          ],
        ),
        const SizedBox(height: VpSpace.xs),
        Row(
          children: [
            Expanded(
              child: ActionButton(
                'Reprogramar',
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => RescheduleScreen(a)),
                ),
                icon: VpIcons.reschedule,
                outlined: true,
              ),
            ),
            const SizedBox(width: VpSpace.xs),
            Expanded(
              child: ActionButton(
                'Cancelar',
                () => _cancel(context),
                icon: VpIcons.cancel,
                outlined: true,
                destructive: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class RescheduleScreen extends StatefulWidget {
  const RescheduleScreen(this.appointment, {super.key});
  final CitizenAppointment appointment;
  @override
  State<RescheduleScreen> createState() => _RescheduleScreenState();
}

class _RescheduleScreenState extends State<RescheduleScreen> {
  Slot? slot;
  String? error;

  Future<void> _save() async {
    final c = CitizenScope.of(context);
    setState(() => error = null);
    try {
      await c.reschedule(widget.appointment.id, slot!.id);
      if (!mounted) return;
      _toast(context, 'Cita reprogramada');
      Navigator.pop(context);
    } on CitizenFailure catch (e) {
      if (!mounted) return;
      setState(
        () => error = e.kind == FailureKind.network
            ? 'Sin conexión: tu cita sigue en el horario anterior.'
            : '${e.message}. Tu cita sigue en el horario anterior.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appointment;
    return PageShell(
      title: 'Reprogramar',
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${a.center} · ${a.vaccine}', style: context.vpText.titleSmall),
          Text(
            'Ahora: ${appointmentWhen(a.start)}',
            style: context.vpText.bodySmall,
          ),
          const SizedBox(height: VpSpace.md),
          SlotPicker(
            centerId: a.centerId,
            selected: slot,
            onSelect: (s) => setState(() => slot = s),
          ),
          if (error != null) Notice(error!, danger: true),
          const SizedBox(height: VpSpace.sm),
          ActionButton(
            'Cambiar a este horario',
            slot == null || slot!.id == a.slotId ? null : _save,
            icon: Icons.check,
            busyLabel: 'Guardando…',
          ),
        ],
      ),
    );
  }
}
