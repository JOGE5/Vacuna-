import 'package:flutter/material.dart';
import '../design_system/components.dart';
import '../design_system/motion.dart';
import '../design_system/tokens.dart';
import '../core/app_store.dart';

class ThemeToggle extends StatelessWidget {
  const ThemeToggle({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return IconButton(
      tooltip: store.darkMode ? 'Activar modo claro' : 'Activar modo oscuro',
      onPressed: store.toggleDarkMode,
      icon: AnimatedSwitcher(
        duration: VpMotion.slow,
        switchInCurve: Curves.elasticOut,
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween(begin: -.5, end: 0.0).animate(a),
          child: ScaleTransition(scale: a, child: child),
        ),
        child: Icon(
          store.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          key: ValueKey(store.darkMode),
        ),
      ),
    );
  }
}

class PageShell extends StatelessWidget {
  const PageShell({
    super.key,
    required this.child,
    this.title,
    this.navIndex,
    this.back = false,
    this.actions = const [],
    this.maxWidth = VpSize.content,
    this.bottomBar,
  });
  final Widget child;
  final String? title;
  final int? navIndex;
  final bool back;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? bottomBar;
  @override
  Widget build(BuildContext context) {
    final nav = bottomBar ?? (navIndex == null ? null : _StaffNav(navIndex!));
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: VpAmbientBackground()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  children: [
                    if (title != null || nav == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          VpSpace.md,
                          VpSpace.sm,
                          VpSpace.md,
                          VpSpace.xxs,
                        ),
                        child: Row(
                          children: [
                            if (back)
                              IconButton(
                                tooltip: 'Volver',
                                onPressed: () => Navigator.maybePop(context),
                                icon: Icon(
                                  Icons.arrow_back,
                                  color: context.vp.brand,
                                ),
                              ),
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: VpMotion.enabled(context) ? VpMotion.medium : Duration.zero,
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [...previous, ?current],
                                ),
                                transitionBuilder: (child, a) => FadeTransition(
                                  opacity: a,
                                  child: SlideTransition(
                                    position: Tween(
                                      begin: const Offset(0, .35),
                                      end: Offset.zero,
                                    ).animate(a),
                                    child: child,
                                  ),
                                ),
                                child: title == null
                                    ? const SizedBox.shrink()
                                    : Semantics(
                                        key: ValueKey(title),
                                        header: true,
                                        child: Text(
                                          title!,
                                          style: context.vpText.headlineSmall,
                                        ),
                                      ),
                              ),
                            ),
                            ...actions,
                            if (nav == null) const ThemeToggle(),
                          ],
                        ),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(VpSpace.md),
                        child: child,
                      ),
                    ),
                    ?nav,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffNav extends StatelessWidget {
  const _StaffNav(this.index);
  final int index;
  static const routes = ['/home', '/campaigns', '/patients', '/more'];
  @override
  Widget build(BuildContext context) => VpNavBar(
    selected: index,
    onSelect: (i) =>
        Navigator.pushNamedAndRemoveUntil(context, routes[i], (r) => false),
    trailing: const ThemeToggle(),
    items: const [
      VpNavItem(Icons.home_outlined, 'Inicio', selectedIcon: Icons.home),
      VpNavItem(
        Icons.campaign_outlined,
        'Campañas',
        selectedIcon: Icons.campaign,
      ),
      VpNavItem(Icons.people_outline, 'Pacientes', selectedIcon: Icons.people),
      VpNavItem(Icons.more_horiz, 'Más'),
    ],
  );
}
