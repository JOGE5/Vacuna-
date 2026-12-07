import 'dart:async';
import 'package:flutter/material.dart';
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
          Icon(
            Icons.health_and_safety_outlined,
            color: c.brand,
            size: large ? 48 : 28,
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
    return Container(
      margin: const EdgeInsets.only(bottom: VpSpace.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: shape,
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: content),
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
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: c.brandSubtle,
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
    return SizedBox(
      width: double.infinity,
      child: widget.outlined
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
              style: danger == null
                  ? null
                  : ElevatedButton.styleFrom(
                      backgroundColor: danger,
                      foregroundColor: c.surface,
                    ),
              icon: mark,
              label: label,
            ),
    );
  }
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
    return Padding(
      padding: const EdgeInsets.only(bottom: VpSpace.sm),
      child: Row(
        children: [
          for (final e in items)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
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
                      decoration: BoxDecoration(
                        color: e == selected ? c.brandSubtle : c.surface,
                        border: Border.all(
                          color: e == selected ? c.brand : c.border,
                        ),
                        borderRadius: BorderRadius.circular(VpRadius.xl),
                      ),
                      child: Text(
                        e,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: e == selected ? c.onBrandSubtle : c.text,
                          fontWeight: e == selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
              Icon(icon, size: 44, color: color),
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
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: height,
      width: width,
      margin: const EdgeInsets.only(bottom: VpSpace.xs),
      decoration: BoxDecoration(
        color: context.vp.surfaceSubtle,
        borderRadius: BorderRadius.circular(VpRadius.sm),
      ),
    ),
  );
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
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: VpSpace.xs,
        horizontal: VpSpace.sm,
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(VpRadius.xl),
                  onTap: () => onSelect(i),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: VpSize.touch),
                    padding: const EdgeInsets.symmetric(vertical: VpSpace.xxs),
                    decoration: BoxDecoration(
                      color: i == selected ? c.brandSubtle : null,
                      borderRadius: BorderRadius.circular(VpRadius.xl),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          i == selected ? items[i].selectedIcon : items[i].icon,
                          color: i == selected ? c.brand : c.textMuted,
                        ),
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: i == selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: i == selected
                                ? c.onBrandSubtle
                                : c.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ?trailing,
        ],
      ),
    );
  }
}
