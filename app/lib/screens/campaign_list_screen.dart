import 'package:flutter/material.dart';
import '../core/app_store.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';

class CampaignListScreen extends StatefulWidget {
  const CampaignListScreen({super.key});
  @override
  State<CampaignListScreen> createState() => _CampaignListScreenState();
}

class _CampaignListScreenState extends State<CampaignListScreen> {
  String query = '', tab = 'Todas';
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final list = s.campaigns.where(
      (c) =>
          c.name.toLowerCase().contains(query.toLowerCase()) &&
          (tab == 'Todas' ||
              c.status ==
                  {
                    'Activas': 'Activa',
                    'Próximas': 'Próxima',
                    'Finalizadas': 'Finalizada',
                  }[tab]),
    );
    return PageShell(
      navIndex: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Brand(),
              const Spacer(),
              IconButton(
                tooltip: tab == 'Activas'
                    ? 'Mostrar todas las campañas'
                    : 'Filtrar campañas activas',
                onPressed: () => setState(
                  () => tab = tab == 'Activas' ? 'Todas' : 'Activas',
                ),
                icon: Icon(Icons.filter_alt_outlined, color: context.vp.brand),
              ),
            ],
          ),
          const Text(
            'Campañas',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          gap,
          SearchBox('Buscar campaña', (v) => setState(() => query = v)),
          Tabs(
            const ['Todas', 'Activas', 'Próximas', 'Finalizadas'],
            tab,
            (v) => setState(() => tab = v),
          ),
          ...list.map(
            (c) => Panel(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CircleMark(icon: Icons.vaccines_outlined, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            StatusBadge(c.status),
                          ],
                        ),
                        gap,
                        Row(
                          children: [
                            Icon(
                              Icons.vaccines_outlined,
                              size: 16,
                              color: context.vp.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                c.vaccine,
                                style: TextStyle(
                                  color: context.vp.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: context.vp.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${dateLabel(c.start)} – ${dateLabel(c.end)}',
                                style: TextStyle(
                                  color: context.vp.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: context.vp.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                c.center,
                                style: TextStyle(
                                  color: context.vp.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              s.selectedCampaign = c;
                              go(context, '/campaign/detail');
                            },
                            label: const Text('Ver detalle'),
                            icon: const Icon(Icons.arrow_forward, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (list.isEmpty) const Notice('No se encontraron campañas'),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 190,
              child: ActionButton(
                'Crear campaña',
                () => go(context, '/campaign/new'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
