import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_store.dart';
import '../../design_system/design_system.dart';
import '../../widgets/page_shell.dart';
import '../citizen_controller.dart';
import '../location.dart';
import '../models.dart';
import 'appointments_tab.dart';
import 'campaign_detail_screen.dart';
import 'center_detail_screen.dart';
import 'citizen_widgets.dart';

class CitizenShell extends StatefulWidget {
  const CitizenShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<CitizenShell> createState() => _CitizenShellState();
}

class _CitizenShellState extends State<CitizenShell> {
  late int tab = widget.initialTab;
  final query = TextEditingController();
  String municipality = 'Todos';
  String vaccine = 'Todas';
  String view = 'Lista';
  LatLng? myLocation;
  String? locationError;
  bool locating = false;

  static const titles = [null, 'Explorar', 'Mis citas', 'Perfil'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = CitizenScope.of(context);
      if (c.catalogState == LoadState.idle) {
        c.loadCatalog();
        c.purgeLegacyPending();
      }
    });
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void go(int i) => setState(() => tab = i);

  void update(VoidCallback change) => setState(change);

  void search(String text) {
    query.text = text;
    setState(() => tab = 1);
  }

  Future<void> locate() async {
    setState(() {
      locating = true;
      locationError = null;
    });
    final r = await currentLocation();
    if (!mounted) return;
    setState(() {
      locating = false;
      myLocation = r.point;
      locationError = r.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (tab) {
      0 => _HomeTab(onSearch: search, onTab: go),
      1 => _ExploreTab(this),
      2 => AppointmentsTab(onExplore: () => go(1)),
      _ => const _ProfileTab(),
    };
    return PageShell(
      title: titles[tab],
      actions: tab == 0 ? const [] : const [ThemeToggle()],
      bottomBar: VpNavBar(
        selected: tab,
        onSelect: go,
        items: const [
          VpNavItem(VpIcons.home, 'Inicio', selectedIcon: Icons.home),
          VpNavItem(VpIcons.explore, 'Explorar'),
          VpNavItem(
            VpIcons.appointments,
            'Mis citas',
            selectedIcon: Icons.event_note,
          ),
          VpNavItem(VpIcons.profile, 'Perfil', selectedIcon: Icons.person),
        ],
      ),
      child: body,
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.onSearch, required this.onTab});
  final ValueChanged<String> onSearch;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = CitizenScope.of(context);
    final catalog = c.catalog;
    final name = store.signedIn && !store.isGuest
        ? store.currentUser.name.split(' ').first
        : null;
    final campaigns = [
      ...?catalog?.campaigns.where((x) => x.status == 'Activa'),
      ...?catalog?.campaigns.where((x) => x.status != 'Activa'),
    ];
    final next = c.nextAppointment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(fit: BoxFit.scaleDown, child: Brand()),
              ),
            ),
            ThemeToggle(),
          ],
        ),
        const SizedBox(height: VpSpace.md),
        VpHero(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null ? 'Hola' : 'Hola, $name',
                style: context.vpText.bodyLarge?.copyWith(
                  color: context.vp.onBrand,
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  'Encuentra dónde vacunarte',
                  style: context.vpText.headlineSmall?.copyWith(
                    color: context.vp.onBrand,
                  ),
                ),
              ),
              const SizedBox(height: VpSpace.md),
              TextField(
                textInputAction: TextInputAction.search,
                onSubmitted: onSearch,
                decoration: const InputDecoration(
                  hintText: 'Vacuna, centro o zona',
                  prefixIcon: Icon(VpIcons.search),
                ),
              ),
            ],
          ),
        ),
        ActionButton(
          'Buscar dónde vacunarme',
          () => onTab(1),
          icon: VpIcons.location,
        ),
        const SizedBox(height: VpSpace.md),
        const CatalogStatus(),
        const PendingReservationNotice(),
        if (next != null) ...[
          SectionTitle('Tu próxima cita', VpIcons.appointments),
          AppointmentSummary(next, onTap: () => onTab(2)),
          const SizedBox(height: VpSpace.sm),
        ],
        if (catalog != null) ...[
          SectionTitle(
            'Campañas vigentes',
            VpIcons.campaign,
            action: campaigns.length > 3
                ? TextButton(
                    onPressed: () => onTab(1),
                    child: const Text('Ver todas'),
                  )
                : null,
          ),
          if (campaigns.isEmpty)
            const VpStateView.empty(
              title: 'No hay campañas vigentes',
              message: 'Cuando se publique una campaña aparecerá aquí.',
              icon: VpIcons.campaign,
            ),
          for (final campaign in campaigns.take(3))
            CampaignRow(
              campaign,
              center: catalog.center(campaign.centerId),
              onTap: () => openCampaign(context, campaign),
            ),
        ] else if (c.catalogState == LoadState.loading)
          const CatalogSkeleton(),
      ],
    );
  }
}

String _plain(String s) {
  const from = 'áéíóúüñÁÉÍÓÚÜÑ';
  const to = 'aeiouunAEIOUUN';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString();
}

class _ExploreTab extends StatefulWidget {
  const _ExploreTab(this.shell);
  final _CitizenShellState shell;
  @override
  State<_ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<_ExploreTab> {
  _CitizenShellState get s => widget.shell;

  List<CitizenCenter> _filter(Catalog catalog) {
    final q = _plain(s.query.text.trim());
    final list = catalog.centers.where((c) {
      if (s.municipality != 'Todos' && c.municipality != s.municipality) {
        return false;
      }
      if (s.vaccine != 'Todas' && !c.vaccines.contains(s.vaccine)) return false;
      if (q.isEmpty) return true;
      final hay = _plain(
        [
          c.name,
          c.address,
          c.zone ?? '',
          c.municipality ?? '',
          ...c.vaccines,
        ].join(' '),
      );
      return q.split(RegExp(r'\s+')).every(hay.contains);
    }).toList();
    final here = s.myLocation;
    if (here != null) {
      list.sort(
        (a, b) => a
            .distanceKm(here.latitude, here.longitude)
            .compareTo(b.distanceKm(here.latitude, here.longitude)),
      );
    }
    return list;
  }

  void _clear() {
    s.query.clear();
    s.update(() {
      s.municipality = 'Todos';
      s.vaccine = 'Todas';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = CitizenScope.of(context);
    final catalog = c.catalog;
    if (catalog == null) {
      return const CatalogStatus(showSkeleton: true);
    }
    final results = _filter(catalog);
    final here = s.myLocation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CatalogStatus(),
        SearchBox(
          'Vacuna, centro o zona',
          (_) => s.update(() {}),
          controller: s.query,
        ),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'Todos', label: Text('Todos')),
              ButtonSegment(value: 'La Paz', label: Text('La Paz')),
              ButtonSegment(value: 'El Alto', label: Text('El Alto')),
            ],
            selected: {s.municipality},
            onSelectionChanged: (v) => s.update(() => s.municipality = v.first),
          ),
        ),
        const SizedBox(height: VpSpace.sm),
        VpFilterChips(
          label: 'Vacuna',
          options: ['Todas', ...catalog.vaccines],
          selected: catalog.vaccines.contains(s.vaccine) ? s.vaccine : 'Todas',
          onSelected: (v) => s.update(() => s.vaccine = v),
        ),
        const SizedBox(height: VpSpace.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: VpSpace.xs,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                results.length == 1 ? '1 centro' : '${results.length} centros',
                style: context.vpText.labelLarge,
              ),
            ),
            TextButton.icon(
              onPressed: s.locating ? null : s.locate,
              icon: s.locating
                  ? const SizedBox.square(
                      dimension: VpSize.iconSm,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(VpIcons.myLocation),
              label: Text(
                here == null ? 'Usar mi ubicación' : 'Actualizar ubicación',
              ),
            ),
          ],
        ),
        if (s.locationError != null)
          Notice(s.locationError!, tone: VpTone.info),
        Tabs(
          const ['Lista', 'Mapa'],
          s.view,
          (v) => s.update(() => s.view = v),
        ),
        if (results.isEmpty)
          VpStateView.empty(
            title: 'No encontramos centros',
            message: 'Prueba con otra vacuna, otra zona o el otro municipio.',
            actionLabel: 'Quitar filtros',
            onAction: _clear,
          )
        else if (s.view == 'Mapa')
          CitizenMapSection(
            centers: results,
            myLocation: here,
            onSelect: (center) => openCenter(context, center),
          )
        else
          for (final center in results)
            CenterRow(
              center,
              distanceKm: here == null || !center.hasLocation
                  ? null
                  : center.distanceKm(here.latitude, here.longitude),
              onTap: () => openCenter(context, center),
            ),
      ],
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab();
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = CitizenScope.of(context);
    final account = store.signedIn && !store.isGuest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Panel(
          child: Row(
            children: [
              CircleMark(
                icon: account ? null : VpIcons.profile,
                text: account ? store.currentUser.initials : null,
              ),
              const SizedBox(width: VpSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account ? store.currentUser.name : 'Sin cuenta',
                      style: context.vpText.titleSmall,
                    ),
                    Text(
                      account
                          ? store.currentUser.email
                          : 'Puedes explorar sin cuenta. Para reservar, inicia sesión.',
                      style: context.vpText.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (account)
          ActionButton(
            'Cerrar sesión',
            () async {
              c.clearAppointments();
              await store.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false);
              }
            },
            icon: Icons.logout,
            outlined: true,
          )
        else
          ActionButton(
            'Iniciar sesión',
            () => Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false),
            icon: Icons.login,
          ),
        const SizedBox(height: VpSpace.md),
        Panel(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Modo oscuro'),
            value: store.darkMode,
            onChanged: (_) => store.toggleDarkMode(),
          ),
        ),
        const SectionTitle('Tus datos', Icons.privacy_tip_outlined),
        Text(
          'Para una cita se guardan el nombre y el documento de la persona que '
          'se vacunará, ligados a tu cuenta. Nadie más puede ver tus citas; el '
          'personal del centro las ve el día de la atención. Tu ubicación solo '
          'se usa en el momento en que pulsas «Usar mi ubicación» y no se guarda.',
          style: context.vpText.bodyMedium,
        ),
        if (c.repository.isDemo) ...[
          const SizedBox(height: VpSpace.md),
          const Notice(
            'Modo demostración: los datos son de ejemplo y se pierden al cerrar la app.',
            tone: VpTone.info,
          ),
        ],
      ],
    );
  }
}

void openCenter(BuildContext context, CitizenCenter center) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => CenterDetailScreen(centerId: center.id),
  ),
);

void openCampaign(BuildContext context, CitizenCampaign campaign) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CampaignDetailScreen(campaignId: campaign.id),
      ),
    );
