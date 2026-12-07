import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'motion.dart';
import 'tokens.dart';

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return Semantics(
      label: 'VacunaPlus',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          VpFloat(
            amplitude: large ? 5 : 0,
            turn: large ? .55 : .3,
            period: Duration(milliseconds: large ? 3600 : 5200),
            child: _BrandMark(size: large ? 48 : 28),
          ),
          const SizedBox(width: VpSpace.xxs),
          Text.rich(
            TextSpan(
              text: 'Vacuna',
              children: [
                TextSpan(
                  text: 'Plus',
                  style: TextStyle(color: c.brand),
                ),
              ],
            ),
            style: TextStyle(
              color: c.text,
              fontSize: large ? 38 : 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: c.brand.withValues(alpha: .35),
            blurRadius: size * .5,
            spreadRadius: -size * .15,
          ),
        ],
      ),
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brand, Color.lerp(c.brand, c.info.icon, .55)!],
        ).createShader(r),
        child: Icon(Icons.health_and_safety_outlined, size: size),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = 14,
    this.onTap,
    this.semanticLabel,
  });
  final Widget child;
  final double padding;
  final VoidCallback? onTap;

  final String? semanticLabel;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final shape = BorderRadius.circular(VpRadius.lg);
    Widget content = Padding(padding: EdgeInsets.all(padding), child: child);
    if (onTap != null) {
      content = InkWell(borderRadius: shape, onTap: onTap, child: content);
      content = semanticLabel != null
          ? Semantics(
              button: true,
              label: semanticLabel,
              excludeSemantics: true,
              child: content,
            )
          : MergeSemantics(child: Semantics(button: true, child: content));
    }
    final body = Material(type: MaterialType.transparency, child: content);
    return VpReveal(
      child: Padding(
        padding: const EdgeInsets.only(bottom: VpSpace.sm),
        child: VpTilt(
          enabled: onTap != null,
          builder: (context, pointer, hovered) => AnimatedContainer(
            duration: VpMotion.medium,
            curve: VpMotion.curve,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: shape,
              border: Border.all(
                color: hovered ? c.brand.withValues(alpha: .55) : c.border,
              ),
              boxShadow: [
                BoxShadow(
                  color: c.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: c.brand.withValues(alpha: hovered ? .22 : 0),
                  blurRadius: 28,
                  spreadRadius: -6,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            foregroundDecoration: pointer == null
                ? null
                : BoxDecoration(
                    borderRadius: shape,
                    gradient: RadialGradient(
                      center: pointer,
                      radius: 1.1,
                      colors: [
                        Colors.white.withValues(
                          alpha: context.isDark ? .06 : .22,
                        ),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
            child: body,
          ),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.tone, this.icon});
  final String text;
  final VpTone? tone;
  final IconData? icon;

  static VpTone toneFor(String text) => switch (text) {
    'Próxima' || 'Pendiente' || 'Por verificar' => VpTone.warning,
    'Inactivo' || 'Cerrado' || 'Suspendida' || 'Sin cupos' => VpTone.danger,
    'Finalizada' || 'Cancelada' => VpTone.neutral,
    'Dato de prueba' => VpTone.info,
    _ => VpTone.success,
  };

  @override
  Widget build(BuildContext context) {
    final t = tone ?? toneFor(text);
    final k = context.vp.tone(t);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VpSpace.xs,
        vertical: VpSpace.xxs,
      ),
      decoration: BoxDecoration(
        color: k.container,
        borderRadius: BorderRadius.circular(VpRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon ?? t.icon, size: 14, color: k.icon),
          const SizedBox(width: VpSpace.xxs),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: k.onContainer,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CircleMark extends StatelessWidget {
  const CircleMark({super.key, this.icon, this.text, this.size = 44});
  final IconData? icon;
  final String? text;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(c.brandSubtle, c.surface, .4)!,
              Color.lerp(c.brandSubtle, c.brand, .22)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: c.brand.withValues(alpha: .18),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: icon != null
            ? Icon(icon, color: c.brand, size: size * .5)
            : Text(
                text ?? '',
                style: TextStyle(
                  color: c.onBrandSubtle,
                  fontSize: size * .32,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}

class ActionButton extends StatefulWidget {
  const ActionButton(
    this.label,
    this.onTap, {
    super.key,
    this.icon = Icons.add,
    this.outlined = false,
    this.destructive = false,
    this.busyLabel,
  });
  final String label;
  final FutureOr<void> Function()? onTap;
  final IconData icon;
  final bool outlined;

  final bool destructive;
  final String? busyLabel;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _working = false;
  bool _hover = false;

  Future<void> _run() async {
    final action = widget.onTap;
    if (_working || action == null) return;
    setState(() => _working = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final enabled = widget.onTap != null && !_working;
    final busy = _working && widget.busyLabel != null;
    final mark = busy
        ? const SizedBox.square(
            dimension: VpSize.iconSm,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(widget.icon, size: VpSize.icon);
    final label = Text(busy ? widget.busyLabel! : widget.label);
    final danger = widget.destructive ? c.danger.icon : null;
    final glossy = enabled && !widget.outlined && danger == null;
    final radius = BorderRadius.circular(VpRadius.md);
    Widget button = widget.outlined
        ? OutlinedButton.icon(
            onPressed: enabled ? _run : null,
            style: danger == null
                ? null
                : OutlinedButton.styleFrom(
                    foregroundColor: danger,
                    side: BorderSide(color: danger),
                  ),
            icon: mark,
            label: label,
          )
        : ElevatedButton.icon(
            onPressed: enabled ? _run : null,
            style: danger != null
                ? ElevatedButton.styleFrom(
                    backgroundColor: danger,
                    foregroundColor: c.surface,
                  )
                : glossy
                ? ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: c.onBrand,
                  )
                : null,
            icon: mark,
            label: label,
          );
    if (glossy) {
      button = AnimatedContainer(
        duration: VpMotion.medium,
        curve: VpMotion.curve,
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(c.brand, c.info.icon, .18)!,
              c.brand,
              Color.lerp(c.brand, c.onBrandSubtle, context.isDark ? 0 : .45)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: c.brand.withValues(alpha: _hover ? .45 : .28),
              blurRadius: _hover ? 22 : 12,
              offset: Offset(0, _hover ? 10 : 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              button,
              Positioned.fill(
                child: IgnorePointer(
                  child: VpLoop(
                    period: const Duration(milliseconds: 3800),
                    builder: (context, t, _) =>
                        CustomPaint(painter: _SheenPainter(t, Colors.white)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: VpPressable(
        enabled: enabled,
        child: SizedBox(width: double.infinity, child: button),
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  _SheenPainter(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = (t / .45).clamp(0.0, 1.0);
    if (p <= 0 || p >= 1) return;
    final band = size.height * 1.6;
    final x = -band + (size.width + band * 2) * Curves.easeInOut.transform(p);
    final rect = Rect.fromLTWH(x - band, 0, band * 2, size.height);
    canvas.save();
    canvas.transform(
      (Matrix4.identity()
            ..translateByDouble(x, size.height / 2, 0, 1)
            ..rotateZ(-math.pi / 9)
            ..translateByDouble(-x, -size.height / 2, 0, 1))
          .storage,
    );
    canvas.drawRect(
      rect.inflate(size.height),
      Paint()
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: .28),
            color.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SheenPainter old) => old.t != t;
}

class SearchBox extends StatelessWidget {
  const SearchBox(this.hint, this.onChanged, {super.key, this.controller});
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: VpSpace.sm),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, this.icon, {super.key, this.action});
  final String title;
  final IconData? icon;

  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return Padding(
      padding: const EdgeInsets.only(bottom: VpSpace.sm),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: c.brand, size: 22),
            const SizedBox(width: VpSpace.xs),
          ],
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: context.vpText.titleSmall),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    super.key,
    this.warning = false,
    this.danger = false,
    this.tone,
    this.title,
    this.action,
  });
  final String text;
  final bool warning;

  final bool danger;
  final VpTone? tone;
  final String? title;

  final Widget? action;

  VpTone get _tone =>
      tone ??
      (danger
          ? VpTone.danger
          : warning
          ? VpTone.warning
          : VpTone.brand);

  @override
  Widget build(BuildContext context) {
    final t = _tone;
    final k = context.vp.tone(t);
    return VpReveal(delay: Duration.zero, child: _noticeBody(t, k));
  }

  Widget _noticeBody(VpTone t, VpToneColors k) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(VpSpace.sm),
      margin: const EdgeInsets.only(bottom: VpSpace.xs),
      decoration: BoxDecoration(
        color: k.container,
        borderRadius: BorderRadius.circular(VpRadius.sm),
        border: Border.all(color: k.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(t.icon, size: VpSize.icon, color: k.icon),
          const SizedBox(width: VpSpace.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: TextStyle(
                      color: k.onContainer,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: k.onContainer,
                  ),
                ),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: VpSpace.xxs),
                    child: action,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class Tabs extends StatelessWidget {
  const Tabs(this.items, this.selected, this.onSelect, {super.key});
  final List<String> items;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final index = math.max(0, items.indexOf(selected));
    return Padding(
      padding: const EdgeInsets.only(bottom: VpSpace.sm),
      child: Container(
        padding: const EdgeInsets.all(VpSpace.xxs),
        decoration: BoxDecoration(
          color: c.surfaceSubtle,
          borderRadius: BorderRadius.circular(VpRadius.xl),
          border: Border.all(color: c.border),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: _SlidingPill(
                count: items.length,
                index: index,
                color: c.surface,
                border: c.brand,
                glow: c.brand.withValues(alpha: .18),
              ),
            ),
            Row(
              children: [
                for (final e in items)
                  Expanded(
                    child: Semantics(
                      selected: e == selected,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(VpRadius.xl),
                        onTap: () => onSelect(e),
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: VpSize.touch,
                          ),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: VpSpace.xxs,
                          ),
                          child: AnimatedDefaultTextStyle(
                            duration: VpMotion.medium,
                            style: TextStyle(
                              fontFamily: Theme.of(
                                context,
                              ).textTheme.bodyMedium?.fontFamily,
                              fontSize: 12,
                              color: e == selected ? c.onBrandSubtle : c.text,
                              fontWeight: e == selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            child: Text(e, textAlign: TextAlign.center),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SlidingPill extends StatelessWidget {
  const _SlidingPill({
    required this.count,
    required this.index,
    required this.color,
    this.border,
    this.glow,
  });
  final int count, index;
  final Color color;
  final Color? border, glow;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth / math.max(1, count);
      return Stack(
        children: [
          AnimatedPositioned(
            duration: VpMotion.slow,
            curve: Curves.easeOutBack,
            left: w * index,
            width: w,
            top: 0,
            bottom: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(VpRadius.xl),
                  border: border == null ? null : Border.all(color: border!),
                  boxShadow: [
                    if (glow != null)
                      BoxShadow(
                        color: glow!,
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

enum VpStateKind { loading, empty, error, offline }

class VpStateView extends StatelessWidget {
  const VpStateView({
    super.key,
    required this.kind,
    required this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  const VpStateView.loading({super.key, this.title = 'Cargando…'})
    : kind = VpStateKind.loading,
      message = null,
      icon = null,
      actionLabel = null,
      onAction = null;

  const VpStateView.empty({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.search_off,
    this.actionLabel,
    this.onAction,
  }) : kind = VpStateKind.empty;

  const VpStateView.error({
    super.key,
    this.title = 'No se pudo cargar',
    this.message = 'Revisa tu conexión y vuelve a intentarlo.',
    this.actionLabel = 'Reintentar',
    this.onAction,
  }) : kind = VpStateKind.error,
       icon = Icons.error_outline;

  const VpStateView.offline({
    super.key,
    this.title = 'Sin conexión',
    this.message =
        'No hay datos guardados para mostrar. Conéctate a internet y vuelve a intentarlo.',
    this.actionLabel = 'Reintentar',
    this.onAction,
  }) : kind = VpStateKind.offline,
       icon = Icons.cloud_off_outlined;

  final VpStateKind kind;
  final String title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final color = switch (kind) {
      VpStateKind.error => c.danger.icon,
      VpStateKind.offline => c.offline.icon,
      _ => c.brand,
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: VpSpace.lg,
          horizontal: VpSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kind == VpStateKind.loading)
              const SizedBox.square(
                dimension: 36,
                child: CircularProgressIndicator(),
              )
            else
              VpFloat(
                amplitude: 5,
                turn: .4,
                child: Icon(icon, size: 44, color: color),
              ),
            const SizedBox(height: VpSpace.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.vpText.titleSmall,
            ),
            if (message != null) ...[
              const SizedBox(height: VpSpace.xxs),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.vpText.bodyMedium?.copyWith(color: c.textMuted),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: VpSpace.md),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class VpStaleNotice extends StatelessWidget {
  const VpStaleNotice({super.key, required this.savedAt, this.onRefresh});
  final DateTime savedAt;
  final VoidCallback? onRefresh;
  @override
  Widget build(BuildContext context) {
    final h = savedAt.hour.toString().padLeft(2, '0');
    final m = savedAt.minute.toString().padLeft(2, '0');
    final d =
        '${savedAt.day.toString().padLeft(2, '0')}/'
        '${savedAt.month.toString().padLeft(2, '0')}';
    return Notice(
      'Muestra lo último que se consultó ($d a las $h:$m). '
      'Horarios y cupos pueden haber cambiado.',
      tone: VpTone.offline,
      title: 'Sin conexión',
      action: onRefresh == null
          ? null
          : TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: VpSize.icon),
              label: const Text('Actualizar'),
            ),
    );
  }
}

class VpSkeleton extends StatelessWidget {
  const VpSkeleton({super.key, this.height = 16, this.width});
  final double height;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    return ExcludeSemantics(
      child: Container(
        height: height,
        width: width,
        margin: const EdgeInsets.only(bottom: VpSpace.xs),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(VpRadius.sm),
          child: VpLoop(
            period: const Duration(milliseconds: 1500),
            builder: (context, t, _) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1 + t * 4 - 1.5, 0),
                  end: Alignment(t * 4 - 1.5, 0),
                  colors: [
                    c.surfaceSubtle,
                    Color.lerp(c.surfaceSubtle, c.brand, .12)!,
                    c.surfaceSubtle,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VpListRow extends StatelessWidget {
  const VpListRow({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.details = const [],
    this.trailing,
    this.footer,
    this.onTap,
  });
  final String title;
  final IconData? icon;
  final String? subtitle;
  final Widget? footer;

  final List<(IconData, String)> details;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final lines = <Widget>[
      Text(title, style: context.vpText.titleSmall),
      if (subtitle != null) Text(subtitle!, style: context.vpText.bodySmall),
      for (final (i, text) in details)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(i, size: 14, color: c.textMuted),
              ),
              const SizedBox(width: VpSpace.xxs),
              Expanded(child: Text(text, style: context.vpText.bodySmall)),
            ],
          ),
        ),
      if (stacked && trailing != null)
        Padding(
          padding: const EdgeInsets.only(top: VpSpace.xs),
          child: trailing!,
        ),
      if (footer != null)
        Padding(
          padding: const EdgeInsets.only(top: VpSpace.xs),
          child: footer!,
        ),
    ];
    return Panel(
      padding: VpSpace.sm,
      onTap: onTap,
      child: Row(
        children: [
          if (icon != null && !stacked) ...[
            CircleMark(icon: icon),
            const SizedBox(width: VpSpace.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines,
            ),
          ),
          if (trailing != null && !stacked) ...[
            const SizedBox(width: VpSpace.xs),
            trailing!,
          ],
          if (onTap != null) Icon(Icons.chevron_right, color: c.textMuted),
        ],
      ),
    );
  }
}

class VpInfoRow extends StatelessWidget {
  const VpInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.missing = 'Sin información. Confírmalo con el centro.',
  });
  final IconData icon;
  final String label;
  final String? value;
  final String missing;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final has = value != null && value!.trim().isNotEmpty;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VpSpace.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: VpSize.icon, color: c.brand),
            const SizedBox(width: VpSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.vpText.labelSmall),
                  Text(
                    has ? value! : missing,
                    style: has
                        ? context.vpText.bodyMedium
                        : context.vpText.bodyMedium?.copyWith(
                            color: c.textMuted,
                            fontStyle: FontStyle.italic,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VpFilterChips extends StatelessWidget {
  const VpFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.label,
  });
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    container: true,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: VpSpace.xs),
              child: ChoiceChip(
                label: Text(o),
                selected: o == selected,
                onSelected: (_) => onSelected(o),
                materialTapTargetSize: MaterialTapTargetSize.padded,
              ),
            ),
        ],
      ),
    ),
  );
}

class VpNavItem {
  const VpNavItem(this.icon, this.label, {IconData? selectedIcon})
    : selectedIcon = selectedIcon ?? icon;
  final IconData icon, selectedIcon;
  final String label;
}

class VpNavBar extends StatelessWidget {
  const VpNavBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    this.trailing,
  });
  final List<VpNavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final radius = BorderRadius.circular(VpRadius.xl + VpSpace.xxs);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VpSpace.sm,
        VpSpace.xxs,
        VpSpace.sm,
        VpSpace.sm,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: c.brand.withValues(alpha: context.isDark ? .18 : .14),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: .88),
                borderRadius: radius,
                border: Border.all(color: c.border),
              ),
              padding: const EdgeInsets.all(VpSpace.xxs),
              child: Row(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _SlidingPill(
                            count: items.length,
                            index: selected.clamp(0, items.length - 1),
                            color: c.brandSubtle,
                            glow: c.brand.withValues(alpha: .20),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < items.length; i++)
                              Expanded(child: _navButton(context, i)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navButton(BuildContext context, int i) {
    final c = context.vp;
    final on = i == selected;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(VpRadius.xl),
        onTap: () => onSelect(i),
        child: Container(
          constraints: const BoxConstraints(minHeight: VpSize.touch),
          padding: const EdgeInsets.symmetric(vertical: VpSpace.xxs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: on ? 1.18 : 1,
                duration: VpMotion.slow,
                curve: Curves.elasticOut,
                child: AnimatedSlide(
                  offset: Offset(0, on ? -.08 : 0),
                  duration: VpMotion.medium,
                  curve: VpMotion.curve,
                  child: Icon(
                    on ? items[i].selectedIcon : items[i].icon,
                    color: on ? c.brand : c.textMuted,
                  ),
                ),
              ),
              Text(
                items[i].label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: on ? FontWeight.bold : FontWeight.normal,
                  color: on ? c.onBrandSubtle : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VpHero extends StatelessWidget {
  const VpHero({super.key, required this.child, this.orbSize = 190});
  final Widget child;
  final double orbSize;
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final dark = context.isDark;
    final colors = [
      c.brand,
      Color.lerp(c.brand, c.info.icon, dark ? .25 : .45)!,
      dark ? Color.lerp(c.brand, c.info.icon, .4)! : c.onBrandSubtle,
    ];
    final radius = BorderRadius.circular(VpRadius.xl + VpSpace.xxs);
    return VpReveal(
      delay: Duration.zero,
      child: Padding(
        padding: const EdgeInsets.only(bottom: VpSpace.md),
        child: VpLoop(
          period: const Duration(seconds: 14),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: -orbSize * .18,
                top: -orbSize * .12,
                child: VpFloat(
                  amplitude: 6,
                  turn: .15,
                  period: const Duration(milliseconds: 5200),
                  child: VpOrb3D(
                    size: orbSize,
                    color: c.onBrand,
                    accent: VpColors.dark.warning.icon,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  VpSpace.lg,
                  VpSpace.lg,
                  orbSize * .45,
                  VpSpace.lg,
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: c.onBrand),
                  child: IconTheme.merge(
                    data: IconThemeData(color: c.onBrand),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
          builder: (context, t, child) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
                transform: GradientRotation(math.sin(t * 2 * math.pi) * .6),
              ),
              boxShadow: [
                BoxShadow(
                  color: c.brand.withValues(alpha: dark ? .25 : .35),
                  blurRadius: 32,
                  spreadRadius: -8,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: ClipRRect(borderRadius: radius, child: child),
          ),
        ),
      ),
    );
  }
}
