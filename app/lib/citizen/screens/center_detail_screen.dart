import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/supabase_config.dart';
import '../../design_system/design_system.dart';
import '../../widgets/page_shell.dart';
import '../citizen_controller.dart';
import '../models.dart';
import 'booking_flow_screen.dart';
import 'campaign_detail_screen.dart';
import 'citizen_widgets.dart';

Uri directionsTo(CitizenCenter c) => Uri.https('www.google.com', '/maps/dir/', {
  'api': '1',
  'destination': '${c.lat},${c.lng}',
});

class CenterDetailScreen extends StatelessWidget {
  const CenterDetailScreen({super.key, required this.centerId});
  final int centerId;

  @override
  Widget build(BuildContext context) {
    final c = CitizenScope.of(context);
    final center = c.catalog?.center(centerId);
    if (center == null) {
      return const PageShell(
        title: 'Centro',
        back: true,
        child: VpStateView.empty(
          title: 'Este centro ya no está disponible',
          message: 'Vuelve a la lista para ver los centros actuales.',
        ),
      );
    }
    final campaigns = c.catalog!.campaignsAt(center.id);
    final open = center.isOpenAt(DateTime.now());
    final bookable =
        center.canBook &&
        campaigns.any(
          (x) => !x.suspended && center.vaccines.contains(x.vaccine),
        );
    return PageShell(
      title: center.name,
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: VpSpace.xs,
            runSpacing: VpSpace.xs,
            children: [
              if (center.offersVaccination)
                const StatusBadge('Vacunación con cita', icon: VpIcons.vaccine)
              else
                const StatusBadge(
                  'Sin servicio de vacunación',
                  tone: VpTone.neutral,
                ),
              StatusBadge(
                open ? 'Abierto ahora' : 'Cerrado ahora',
                tone: open ? VpTone.success : VpTone.danger,
              ),
              StatusBadge(center.verification.label),
            ],
          ),
          const SizedBox(height: VpSpace.md),
          if (center.verification == Verification.testData)
            const Notice(
              'Dato de prueba: este centro no es un establecimiento verificado.',
              tone: VpTone.info,
            ),
          if (bookable)
            ActionButton(
              'Reservar cita',
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BookingFlowScreen(centerId: center.id),
                ),
              ),
              icon: VpIcons.book,
            )
          else
            Notice(
              !center.offersVaccination
                  ? 'Este centro no tiene vacunación con cita registrada.'
                  : 'Ahora no hay vacunas disponibles para reservar en este centro.',
              tone: VpTone.warning,
            ),
          const SizedBox(height: VpSpace.xs),
          Row(
            children: [
              if (center.hasLocation)
                Expanded(
                  child: ActionButton(
                    'Cómo llegar',
                    () => launchUrl(
                      directionsTo(center),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: VpIcons.directions,
                    outlined: true,
                  ),
                ),
              if (center.phone != null) ...[
                if (center.hasLocation) const SizedBox(width: VpSpace.xs),
                Expanded(
                  child: ActionButton(
                    'Llamar',
                    () => launchUrl(Uri(scheme: 'tel', path: center.phone)),
                    icon: VpIcons.call,
                    outlined: true,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Información', null),
          Panel(
            child: Column(
              children: [
                VpInfoRow(
                  icon: VpIcons.location,
                  label: 'Dirección',
                  value: [
                    center.address,
                    ?center.zone,
                    ?center.municipality,
                  ].join(' · '),
                ),
                VpInfoRow(
                  icon: Icons.signpost_outlined,
                  label: 'Cómo reconocerlo',
                  value: center.reference,
                ),
                VpInfoRow(
                  icon: VpIcons.schedule,
                  label: 'Horario del servicio de vacunación',
                  value: center.scheduleLabel(),
                ),
                VpInfoRow(
                  icon: VpIcons.vaccine,
                  label: 'Vacunas disponibles',
                  value: center.vaccines.join(', '),
                  missing: 'Sin vacunas con existencias registradas.',
                ),
                VpInfoRow(
                  icon: VpIcons.call,
                  label: 'Teléfono',
                  value: center.phone,
                ),
                VpInfoRow(
                  icon: VpIcons.accessibility,
                  label: 'Accesibilidad',
                  value: center.accessibility,
                ),
              ],
            ),
          ),
          const SizedBox(height: VpSpace.md),
          const SectionTitle('Campañas en este centro', null),
          if (campaigns.isEmpty)
            Text(
              'No hay campañas vigentes en este centro.',
              style: context.vpText.bodyMedium,
            ),
          for (final campaign in campaigns)
            CampaignRow(
              campaign,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CampaignDetailScreen(campaignId: campaign.id),
                ),
              ),
            ),
          const SizedBox(height: VpSpace.md),
          const SectionTitle('Fotos', null),
          if (center.photos.isEmpty)
            Text(
              'Todavía no hay fotos autorizadas de este centro.',
              style: context.vpText.bodyMedium?.copyWith(
                color: context.vp.textMuted,
              ),
            )
          else
            _Gallery(center.photos),
          const SizedBox(height: VpSpace.md),
          const SectionTitle('Fuente de los datos', null),
          _Source(center),
        ],
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source(this.center);
  final CitizenCenter center;
  @override
  Widget build(BuildContext context) {
    if (center.verification != Verification.verified) {
      return Text(
        center.verification == Verification.testData
            ? 'Dato de prueba, sin fuente oficial.'
            : 'Pendiente de verificación con una fuente oficial.',
        style: context.vpText.bodyMedium,
      );
    }
    final d = center.verifiedOn!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Verificado el ${d.day.toString().padLeft(2, '0')}/'
          '${d.month.toString().padLeft(2, '0')}/${d.year}.',
          style: context.vpText.bodyMedium,
        ),
        if (center.sourceUrl != null)
          TextButton.icon(
            onPressed: () => launchUrl(
              Uri.parse(center.sourceUrl!),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(VpIcons.source),
            label: const Text('Ver la fuente'),
          ),
      ],
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery(this.photos);
  final List<CenterPhoto> photos;
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final pages = PageController();
  int index = 0;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (VpMotion.enabled(context)) {
      pages.animateToPage(i, duration: VpMotion.medium, curve: VpMotion.curve);
    } else {
      pages.jumpToPage(i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(VpRadius.lg),
            child: PageView(
              controller: pages,
              onPageChanged: (i) => setState(() => index = i),
              children: [
                for (final photo in widget.photos) _PublishedCenterPhoto(photo),
              ],
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Foto anterior',
              onPressed: index == 0 ? null : () => _go(index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${index + 1} de ${widget.photos.length}',
                textAlign: TextAlign.center,
                style: context.vpText.labelSmall,
              ),
            ),
            IconButton(
              tooltip: 'Foto siguiente',
              onPressed: index == widget.photos.length - 1
                  ? null
                  : () => _go(index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(p.description, style: context.vpText.bodyMedium),
        Text(
          'Autorizada por ${p.authorizedBy}'
          '${p.license.isEmpty ? '' : ' · ${p.license}'}',
          style: context.vpText.bodySmall,
        ),
      ],
    );
  }
}

class _PublishedCenterPhoto extends StatefulWidget {
  const _PublishedCenterPhoto(this.photo);
  final CenterPhoto photo;

  @override
  State<_PublishedCenterPhoto> createState() => _PublishedCenterPhotoState();
}

class _PublishedCenterPhotoState extends State<_PublishedCenterPhoto> {
  late final url = VacunaSupabase.client.storage
      .from('fotos-centros')
      .createSignedUrl(widget.photo.path, 300);

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: url,
    builder: (context, result) {
      final fallback = ColoredBox(
        color: context.vp.surfaceSubtle,
        child: Center(
          child: Text(
            result.connectionState == ConnectionState.waiting
                ? 'Cargando foto'
                : 'No se pudo cargar la foto',
            style: context.vpText.bodySmall,
          ),
        ),
      );
      final href = result.data;
      return href == null
          ? fallback
          : Image.network(
              href,
              fit: BoxFit.cover,
              semanticLabel: widget.photo.description,
              errorBuilder: (_, _, _) => fallback,
            );
    },
  );
}
