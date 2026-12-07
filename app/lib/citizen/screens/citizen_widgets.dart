import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../design_system/design_system.dart';
import '../citizen_controller.dart';
import '../format.dart';
import '../models.dart';
import '../widgets/citizen_map.dart';

class CatalogStatus extends StatelessWidget {
  const CatalogStatus({super.key, this.showSkeleton = false});
  final bool showSkeleton;
  @override
  Widget build(BuildContext context) {
    final c = CitizenScope.of(context);
    final catalog = c.catalog;
    if (catalog == null) {
      if (c.catalogState == LoadState.error) {
        return c.catalogError == 'Sin conexión'
            ? VpStateView.offline(onAction: () => c.loadCatalog(force: true))
            : VpStateView.error(onAction: () => c.loadCatalog(force: true));
      }
      return showSkeleton ? const CatalogSkeleton() : const SizedBox.shrink();
    }
    return Column(
      children: [
        if (c.catalogFromCache)
          VpStaleNotice(
            savedAt: catalog.generatedAt.toLocal(),
            onRefresh: () => c.loadCatalog(force: true),
          ),
        if (c.repository.isDemo)
          const Notice(
            'Modo demostración: centros, campañas y citas son de ejemplo.',
            tone: VpTone.info,
          )
        else if (catalog.hasTestData)
          const Notice(
            'Hay centros marcados como «Dato de prueba»: no son establecimientos '
            'verificados. Úsalos solo para probar la aplicación.',
            tone: VpTone.info,
          ),
      ],
    );
  }
}

class CatalogSkeleton extends StatelessWidget {
  const CatalogSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando centros y campañas',
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VpSkeleton(height: 18, width: 200),
                VpSkeleton(width: 260),
                VpSkeleton(width: 140),
              ],
            ),
          ),
      ],
    ),
  );
}

class PendingReservationNotice extends StatefulWidget {
  const PendingReservationNotice({super.key});
  @override
  State<PendingReservationNotice> createState() => _PendingState();
}

class _PendingState extends State<PendingReservationNotice> {
  bool working = false;
  @override
  Widget build(BuildContext context) {
    final c = CitizenScope.of(context);
    if (c.pending == null) return const SizedBox.shrink();
    return Notice(
      'Una reserva quedó sin respuesta del servidor. Todavía no sabemos si se '
      'guardó; verifícalo antes de reservar otra vez.',
      title: 'Reserva sin confirmar',
      tone: VpTone.warning,
      action: TextButton.icon(
        onPressed: working
            ? null
            : () async {
                setState(() => working = true);
                final r = await c.reconcilePending();
                if (!mounted) return;
                setState(() => working = false);
                final text = switch (r) {
                  BookingConfirmed() => 'Tu cita está confirmada.',
                  BookingRejected(:final message) => 'No se guardó: $message',
                  BookingUnknown() =>
                    'Sigue sin respuesta. Revisa tu conexión.',
                  null => null,
                };
                if (text != null && context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(text)));
                }
              },
        icon: const Icon(VpIcons.refresh, size: VpSize.icon),
        label: const Text('Verificar ahora'),
      ),
    );
  }
}

class AppointmentSummary extends StatelessWidget {
  const AppointmentSummary(this.a, {super.key, this.onTap});
  final CitizenAppointment a;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => VpListRow(
    icon: VpIcons.book,
    title: appointmentWhen(a.start),
    subtitle: '${a.center} · ${a.vaccine}',
    details: [(Icons.confirmation_number_outlined, 'Código ${a.code}')],
    trailing: StatusBadge(a.status.label, tone: toneFor(a.status)),
    onTap: onTap,
  );
}

VpTone toneFor(AppointmentStatus s) => switch (s) {
  AppointmentStatus.confirmed || AppointmentStatus.arrived => VpTone.success,
  AppointmentStatus.attended => VpTone.info,
  AppointmentStatus.cancelled => VpTone.neutral,
  AppointmentStatus.noShow || AppointmentStatus.notVaccinated => VpTone.warning,
};

class CampaignRow extends StatelessWidget {
  const CampaignRow(this.campaign, {super.key, this.center, this.onTap});
  final CitizenCampaign campaign;
  final CitizenCenter? center;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => VpListRow(
    icon: VpIcons.vaccine,
    title: campaign.name,
    subtitle: '${campaign.vaccine} · ${campaign.population}',
    details: [
      (VpIcons.calendar, dateRange(campaign.start, campaign.end)),
      if (center != null) (VpIcons.location, center!.name),
    ],
    trailing: StatusBadge(campaign.status),
    onTap: onTap,
  );
}

class CenterRow extends StatelessWidget {
  const CenterRow(this.center, {super.key, this.distanceKm, this.onTap});
  final CitizenCenter center;
  final double? distanceKm;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final open = center.isOpenAt(DateTime.now());
    final place = [?center.zone, ?center.municipality].join(' · ');
    return VpListRow(
      icon: VpIcons.center,
      title: center.name,
      subtitle: place.isEmpty ? center.address : place,
      details: [
        if (center.scheduleLabel().isNotEmpty)
          (VpIcons.schedule, center.scheduleLabel().split('\n').first),
        (
          VpIcons.vaccine,
          center.vaccines.isEmpty
              ? 'Sin vacunas con existencias registradas'
              : center.vaccines.join(', '),
        ),
        if (distanceKm != null)
          (
            VpIcons.directions,
            'A ${distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km en línea recta',
          ),
      ],
      trailing: center.offersVaccination
          ? StatusBadge(open ? 'Abierto' : 'Cerrado')
          : const StatusBadge('Sin vacunación', tone: VpTone.neutral),
      footer: center.verification == Verification.verified
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(center.verification.label),
            ),
      onTap: onTap,
    );
  }
}

class CitizenMapSection extends StatelessWidget {
  const CitizenMapSection({
    super.key,
    required this.centers,
    required this.onSelect,
    this.myLocation,
  });
  final List<CitizenCenter> centers;
  final ValueChanged<CitizenCenter> onSelect;
  final LatLng? myLocation;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CitizenMap(centers: centers, onSelect: onSelect, myLocation: myLocation),
      const SizedBox(height: VpSpace.xs),
      Text(
        'Toca un marcador para ver el centro. La pestaña «Lista» muestra los '
        'mismos centros.',
        style: context.vpText.bodySmall,
      ),
    ],
  );
}
