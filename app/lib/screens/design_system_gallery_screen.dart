import 'package:flutter/material.dart';
import '../design_system/components.dart';
import '../design_system/icons.dart';
import '../design_system/tokens.dart';
import '../widgets/page_shell.dart';

class DesignSystemGalleryScreen extends StatefulWidget {
  const DesignSystemGalleryScreen({super.key});
  @override
  State<DesignSystemGalleryScreen> createState() =>
      _DesignSystemGalleryScreenState();
}

class _DesignSystemGalleryScreenState extends State<DesignSystemGalleryScreen> {
  String filter = 'Todas';
  String tab = 'Mapa';
  int nav = 0;
  bool switchOn = true;
  final field = TextEditingController(text: 'Centro de Salud');

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return PageShell(
      title: 'Sistema de diseño',
      back: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VacunaPlus v0.1 · ${context.isDark ? 'Tema oscuro' : 'Tema claro'}',
            style: context.vpText.bodySmall,
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Colores', Icons.palette_outlined),
          Wrap(
            spacing: VpSpace.xs,
            runSpacing: VpSpace.xs,
            children: [
              _Swatch('brand', c.brand, c.onBrand),
              _Swatch('brandSubtle', c.brandSubtle, c.onBrandSubtle),
              _Swatch('surface', c.surface, c.text),
              _Swatch('surfaceSubtle', c.surfaceSubtle, c.text),
              _Swatch('background', c.background, c.textMuted),
              _Swatch('success', c.success.container, c.success.onContainer),
              _Swatch('info', c.info.container, c.info.onContainer),
              _Swatch('warning', c.warning.container, c.warning.onContainer),
              _Swatch('danger', c.danger.container, c.danger.onContainer),
              _Swatch('offline', c.offline.container, c.offline.onContainer),
            ],
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Tipografía', Icons.text_fields),
          _type('displaySmall · 32', context.vpText.displaySmall),
          _type('headlineSmall · 26', context.vpText.headlineSmall),
          _type('titleLarge · 22', context.vpText.titleLarge),
          _type('titleMedium · 18', context.vpText.titleMedium),
          _type('titleSmall · 16', context.vpText.titleSmall),
          _type('bodyLarge · 16', context.vpText.bodyLarge),
          _type('bodyMedium · 14', context.vpText.bodyMedium),
          _type('bodySmall · 12', context.vpText.bodySmall),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Espaciado', Icons.straighten),
          for (final (name, value) in const [
            ('xxs', VpSpace.xxs),
            ('xs', VpSpace.xs),
            ('sm', VpSpace.sm),
            ('md', VpSpace.md),
            ('lg', VpSpace.lg),
            ('xl', VpSpace.xl),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: VpSpace.xxs),
              child: Row(
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      '$name · ${value.toInt()}',
                      style: context.vpText.bodySmall,
                    ),
                  ),
                  Container(width: value, height: 12, color: c.brand),
                ],
              ),
            ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Botones', Icons.smart_button_outlined),
          ActionButton('Acción principal', () {}, icon: Icons.check),
          const SizedBox(height: VpSpace.xs),
          ActionButton(
            'Acción secundaria',
            () {},
            icon: Icons.map_outlined,
            outlined: true,
          ),
          const SizedBox(height: VpSpace.xs),
          ActionButton(
            'Con indicador de espera',
            () => Future<void>.delayed(const Duration(seconds: 2)),
            icon: Icons.event_available_outlined,
            busyLabel: 'Confirmando…',
          ),
          const SizedBox(height: VpSpace.xs),
          const ActionButton('Deshabilitado', null, icon: Icons.block),
          const SizedBox(height: VpSpace.xs),
          ActionButton(
            'Cancelar cita',
            () {},
            icon: Icons.event_busy_outlined,
            outlined: true,
            destructive: true,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {},
              child: const Text('Botón de texto'),
            ),
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Campos', Icons.edit_outlined),
          TextField(
            controller: field,
            decoration: const InputDecoration(
              labelText: 'Nombre del centro',
              prefixIcon: Icon(Icons.local_hospital_outlined),
            ),
          ),
          const SizedBox(height: VpSpace.sm),
          const TextField(
            decoration: InputDecoration(
              labelText: 'Documento',
              errorText: 'Escribe el documento',
            ),
          ),
          const SizedBox(height: VpSpace.sm),
          const TextField(
            enabled: false,
            decoration: InputDecoration(labelText: 'Campo deshabilitado'),
          ),
          const SizedBox(height: VpSpace.sm),
          SearchBox('Buscar vacuna o centro', (_) {}),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Interruptor'),
            value: switchOn,
            onChanged: (v) => setState(() => switchOn = v),
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Filtros y pestañas', Icons.filter_list),
          VpFilterChips(
            label: 'Vacuna',
            options: const ['Todas', 'Influenza', 'Sarampión', 'VPH'],
            selected: filter,
            onSelected: (v) => setState(() => filter = v),
          ),
          const SizedBox(height: VpSpace.sm),
          Tabs(const ['Mapa', 'Lista'], tab, (v) => setState(() => tab = v)),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Insignias', Icons.label_outline),
          const Wrap(
            spacing: VpSpace.xs,
            runSpacing: VpSpace.xs,
            children: [
              StatusBadge('Activa'),
              StatusBadge('Próxima'),
              StatusBadge('Finalizada'),
              StatusBadge('Cerrado'),
              StatusBadge('Suspendida'),
              StatusBadge('Dato de prueba'),
            ],
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Avisos', Icons.campaign_outlined),
          const Notice('Mensaje informativo de la marca.'),
          const Notice(
            'Los horarios pueden cambiar en feriados.',
            tone: VpTone.info,
          ),
          const Notice('Quedan pocos cupos en esta franja.', warning: true),
          const Notice('Esta campaña está suspendida.', danger: true),
          const Notice(
            'Tu cita quedó confirmada.',
            tone: VpTone.success,
            title: 'Listo',
          ),
          VpStaleNotice(
            savedAt: DateTime.now().subtract(const Duration(hours: 3)),
            onRefresh: () {},
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Tarjetas y filas', Icons.view_agenda_outlined),
          VpListRow(
            icon: Icons.location_on_outlined,
            title: 'Centro de ejemplo',
            subtitle: 'Dirección de ejemplo',
            details: const [
              (Icons.schedule, 'Lun a vie · 08:00–16:00'),
              (Icons.vaccines_outlined, 'Influenza, Sarampión'),
            ],
            trailing: const StatusBadge('Abierto'),
            onTap: () {},
          ),
          const Panel(
            child: VpInfoRow(
              icon: Icons.accessible,
              label: 'Accesibilidad',
              value: null,
            ),
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Estados', Icons.layers_outlined),
          const Panel(child: VpStateView.loading()),
          const Panel(
            child: Column(
              children: [
                VpSkeleton(height: 20, width: 180),
                VpSkeleton(),
                VpSkeleton(width: 240),
              ],
            ),
          ),
          Panel(
            child: VpStateView.empty(
              title: 'No hay centros con esa vacuna',
              message: 'Prueba con otra vacuna o con el otro municipio.',
              actionLabel: 'Quitar filtros',
              onAction: () {},
            ),
          ),
          Panel(child: VpStateView.error(onAction: () {})),
          Panel(child: VpStateView.offline(onAction: () {})),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Navegación', Icons.menu),
          ClipRRect(
            borderRadius: BorderRadius.circular(VpRadius.lg),
            child: VpNavBar(
              selected: nav,
              onSelect: (i) => setState(() => nav = i),
              items: const [
                VpNavItem(
                  Icons.home_outlined,
                  'Inicio',
                  selectedIcon: Icons.home,
                ),
                VpNavItem(
                  Icons.travel_explore,
                  'Explorar',
                  selectedIcon: Icons.travel_explore,
                ),
                VpNavItem(
                  Icons.event_note_outlined,
                  'Mis citas',
                  selectedIcon: Icons.event_note,
                ),
                VpNavItem(
                  Icons.person_outline,
                  'Perfil',
                  selectedIcon: Icons.person,
                ),
              ],
            ),
          ),
          const SizedBox(height: VpSpace.lg),
          const SectionTitle('Iconos', Icons.interests_outlined),
          Wrap(
            spacing: VpSpace.xs,
            runSpacing: VpSpace.xs,
            children: [
              for (final icon in VpIcons.catalog)
                SizedBox(
                  width: 100,
                  child: Panel(
                    padding: VpSpace.xs,
                    child: Column(
                      children: [
                        Icon(
                          icon.data,
                          color: c.brand,
                          semanticLabel: icon.label,
                        ),
                        const SizedBox(height: VpSpace.xxs),
                        Text(
                          icon.label,
                          textAlign: TextAlign.center,
                          style: context.vpText.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Text(
            'Material Symbols · Apache License 2.0 (Google)',
            style: context.vpText.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _type(String label, TextStyle? style) => Padding(
    padding: const EdgeInsets.only(bottom: VpSpace.xxs),
    child: Text(label, style: style),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.background, this.foreground);
  final String name;
  final Color background, foreground;
  @override
  Widget build(BuildContext context) => Container(
    width: 104,
    height: 56,
    padding: const EdgeInsets.all(VpSpace.xs),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(VpRadius.sm),
      border: Border.all(color: context.vp.border),
    ),
    alignment: Alignment.bottomLeft,
    child: Text(
      name,
      style: TextStyle(
        color: foreground,
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}
