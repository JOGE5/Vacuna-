import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/design_system.dart';
import '../../widgets/page_shell.dart';
import '../citizen_controller.dart';
import '../format.dart';
import '../models.dart';
import 'booking_flow_screen.dart';
import 'center_detail_screen.dart';

class CampaignDetailScreen extends StatelessWidget {
  const CampaignDetailScreen({super.key, required this.campaignId});
  final int campaignId;

  @override
  Widget build(BuildContext context) {
    final c = CitizenScope.of(context);
    final catalog = c.catalog;
    final matches = catalog?.campaigns.where((x) => x.id == campaignId);
    if (catalog == null || matches == null || matches.isEmpty) {
      return const PageShell(
        title: 'Campaña',
        back: true,
        child: VpStateView.empty(
          title: 'Esta campaña ya no está vigente',
          message: 'Vuelve al inicio para ver las campañas actuales.',
        ),
      );
    }
    final campaign = matches.first;
    final center = catalog.center(campaign.centerId);
    final content = catalog.contentFor(campaign.vaccineId);
    final bookable =
        !campaign.suspended &&
        center != null &&
        center.canBook &&
        center.vaccines.contains(campaign.vaccine);
    return PageShell(
      title: campaign.name,
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusBadge(campaign.status),
          const SizedBox(height: VpSpace.md),
          if (campaign.suspended)
            Notice(
              campaign.suspensionReason.isEmpty
                  ? 'No se aceptan reservas por ahora.'
                  : campaign.suspensionReason,
              title: 'Campaña suspendida',
              danger: true,
            ),
          if (campaign.description.isNotEmpty) ...[
            Text(campaign.description, style: context.vpText.bodyLarge),
            const SizedBox(height: VpSpace.md),
          ],
          Panel(
            child: Column(
              children: [
                VpInfoRow(
                  icon: VpIcons.vaccine,
                  label: 'Vacuna',
                  value: campaign.vaccine,
                ),
                VpInfoRow(
                  icon: VpIcons.population,
                  label: 'Para quién',
                  value: campaign.population,
                ),
                VpInfoRow(
                  icon: VpIcons.calendar,
                  label: 'Vigencia',
                  value: dateRange(campaign.start, campaign.end),
                ),
                VpInfoRow(
                  icon: VpIcons.center,
                  label: 'Dónde',
                  value: center == null
                      ? null
                      : '${center.name} · ${center.address}',
                ),
              ],
            ),
          ),
          if (bookable)
            ActionButton(
              'Reservar en ${center.name}',
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BookingFlowScreen(
                    centerId: center.id,
                    vaccine: campaign.vaccine,
                  ),
                ),
              ),
              icon: VpIcons.book,
            ),
          if (center != null) ...[
            const SizedBox(height: VpSpace.xs),
            ActionButton(
              'Ver el centro',
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CenterDetailScreen(centerId: center.id),
                ),
              ),
              icon: VpIcons.center,
              outlined: true,
            ),
          ],
          const SizedBox(height: VpSpace.lg),
          SectionTitle('Sobre la vacuna', VpIcons.requirements),
          if (content.isEmpty)
            const Notice(
              'La información sobre esta vacuna (requisitos, para quién está '
              'indicada y preguntas frecuentes) todavía no fue revisada por el '
              'área sanitaria. Consúltala en el centro antes de ir.',
              tone: VpTone.info,
            ),
          for (final item in content) _ContentBlock(item),
        ],
      ),
    );
  }
}

class _ContentBlock extends StatelessWidget {
  const _ContentBlock(this.item);
  final PublicContent item;
  @override
  Widget build(BuildContext context) {
    final r = item.reviewedOn;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: context.vpText.titleSmall),
          const SizedBox(height: VpSpace.xxs),
          Text(item.body, style: context.vpText.bodyMedium),
          const SizedBox(height: VpSpace.xs),
          Text(
            'Versión ${item.version}'
            '${r == null ? '' : ' · revisado el ${r.day}/${r.month}/${r.year}'}',
            style: context.vpText.bodySmall,
          ),
          TextButton.icon(
            onPressed: () => launchUrl(
              Uri.parse(item.sourceUrl),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(VpIcons.source),
            label: const Text('Fuente'),
          ),
        ],
      ),
    );
  }
}
