import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:flutter/material.dart';

import 'tokens.dart';

abstract final class VpMotion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 620);
  static const curve = Curves.easeOutCubic;
  static const bounce = Curves.easeOutBack;

  static bool? debugEnabled;

  static bool enabled(BuildContext context) {
    final forced = debugEnabled;
    if (forced != null) return forced;
    // Las pruebas de widgets usan otro binding y esperan con pumpAndSettle.
    if (WidgetsBinding.instance is! WidgetsFlutterBinding) return false;
    return !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }
}

Matrix4 _perspective([double depth = 0.0012]) =>
    Matrix4.identity()..setEntry(3, 2, depth);

class VpReveal extends StatefulWidget {
  const VpReveal({super.key, required this.child, this.delay});
  final Widget child;
  final Duration? delay;
  @override
  State<VpReveal> createState() => _VpRevealState();
}

class _VpRevealState extends State<VpReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: VpMotion.slow,
  );
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!VpMotion.enabled(context)) {
      _c.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(widget.delay ?? _delayByPosition(), () {
        if (mounted) _c.forward();
      });
    });
  }

  Duration _delayByPosition() {
    final box = context.findRenderObject();
    final h = MediaQuery.sizeOf(context).height;
    if (box is! RenderBox || !box.hasSize || h <= 0) return Duration.zero;
    final dy = box.localToGlobal(Offset.zero).dy;
    if (!dy.isFinite) return Duration.zero;
    return Duration(milliseconds: (dy.clamp(0.0, h) / h * 360).round());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final t = VpMotion.curve.transform(_c.value);
      final k = 1 - t;
      return Opacity(
        opacity: t,
        child: Transform(
          alignment: Alignment.topCenter,
          transform: _perspective()
            ..translateByDouble(0, 32 * k, 0, 1)
            ..rotateX(0.38 * k),
          child: child,
        ),
      );
    },
  );
}

class VpPressable extends StatefulWidget {
  const VpPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = .96,
  });
  final Widget child;
  final bool enabled;
  final double scale;
  @override
  State<VpPressable> createState() => _VpPressableState();
}

class _VpPressableState extends State<VpPressable> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.enabled ? (_) => _set(true) : null,
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && VpMotion.enabled(context) ? widget.scale : 1,
      duration: VpMotion.enabled(context) ? VpMotion.fast : Duration.zero,
      curve: _down ? Curves.easeOut : VpMotion.bounce,
      child: widget.child,
    ),
  );
}

typedef VpTiltBuilder =
    Widget Function(BuildContext context, Alignment? pointer, bool hovered);

class VpTilt extends StatefulWidget {
  const VpTilt({
    super.key,
    required this.builder,
    this.enabled = true,
    this.maxAngle = .09,
  });
  final VpTiltBuilder builder;
  final bool enabled;
  final double maxAngle;
  @override
  State<VpTilt> createState() => _VpTiltState();
}

class _VpTiltState extends State<VpTilt> {
  Alignment? _pointer;
  bool _down = false;

  void _hover(PointerHoverEvent e) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final s = box.size;
    setState(
      () => _pointer = Alignment(
        (e.localPosition.dx / s.width * 2 - 1).clamp(-1.0, 1.0),
        (e.localPosition.dy / s.height * 2 - 1).clamp(-1.0, 1.0),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && VpMotion.enabled(context);
    final p = on ? _pointer : null;
    final a = widget.maxAngle;
    final transform = _perspective(.0009)
      ..rotateX(p == null ? 0 : -p.y * a)
      ..rotateY(p == null ? 0 : p.x * a);
    final scale = _down ? .975 : (p == null ? 1.0 : 1.015);
    return MouseRegion(
      onHover: on ? _hover : null,
      onExit: on ? (_) => setState(() => _pointer = null) : null,
      child: Listener(
        onPointerDown: on ? (_) => setState(() => _down = true) : null,
        onPointerUp: on ? (_) => setState(() => _down = false) : null,
        onPointerCancel: on ? (_) => setState(() => _down = false) : null,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: scale),
          duration: VpMotion.fast,
          curve: VpMotion.curve,
          builder: (context, s, child) => AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: VpMotion.curve,
            transformAlignment: Alignment.center,
            transform: transform.clone()..scaleByDouble(s, s, 1, 1),
            child: child,
          ),
          child: widget.builder(context, p, p != null),
        ),
      ),
    );
  }
}

class VpLoop extends StatefulWidget {
  const VpLoop({
    super.key,
    required this.builder,
    this.period = const Duration(seconds: 6),
    this.child,
  });
  final Duration period;
  final Widget? child;
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  @override
  State<VpLoop> createState() => _VpLoopState();
}

class _VpLoopState extends State<VpLoop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = VpMotion.enabled(context);
    if (on && !_c.isAnimating) _c.repeat();
    if (!on && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) => widget.builder(context, _c.value, child),
  );
}

class VpFloat extends StatelessWidget {
  const VpFloat({
    super.key,
    required this.child,
    this.amplitude = 6,
    this.turn = .35,
    this.period = const Duration(milliseconds: 4200),
  });
  final Widget child;
  final double amplitude;
  final double turn;
  final Duration period;
  @override
  Widget build(BuildContext context) => VpLoop(
    period: period,
    child: child,
    builder: (context, t, child) {
      final w = t * 2 * math.pi;
      return Transform(
        alignment: Alignment.center,
        transform: _perspective()
          ..translateByDouble(0, math.sin(w) * amplitude, 0, 1)
          ..rotateY(math.sin(w) * turn)
          ..rotateX(math.cos(w) * turn * .3),
        child: child,
      );
    },
  );
}

class VpAmbientBackground extends StatelessWidget {
  const VpAmbientBackground({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.vp;
    final dark = context.isDark;
    final colors = [
      c.brand.withValues(alpha: dark ? .10 : .06),
      c.info.icon.withValues(alpha: dark ? .08 : .045),
      c.chartSecondary.withValues(alpha: dark ? .07 : .035),
    ];
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: VpLoop(
            period: const Duration(seconds: 28),
            builder: (context, t, _) => CustomPaint(
              painter: _AmbientPainter(
                t,
                colors,
                c.brand.withValues(alpha: dark ? .18 : .10),
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.t, this.colors, this.dot);
  final double t;
  final List<Color> colors;
  final Color dot;

  static final _seeds = List.generate(22, (i) {
    final r = math.Random(i * 7919 + 13);
    return (r.nextDouble(), r.nextDouble(), r.nextDouble() * 2 + 1.2);
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = t * 2 * math.pi;
    final m = math.max(size.width, size.height);
    final blobs = [
      (
        Offset(
          size.width * (.15 + .18 * math.sin(w)),
          size.height * (.12 + .10 * math.cos(w * 2)),
        ),
        m * .55,
      ),
      (
        Offset(
          size.width * (.88 + .12 * math.cos(w)),
          size.height * (.45 + .18 * math.sin(w)),
        ),
        m * .50,
      ),
      (
        Offset(
          size.width * (.35 + .25 * math.cos(w + 1.7)),
          size.height * (.92 + .08 * math.sin(w * 2 + .5)),
        ),
        m * .60,
      ),
    ];
    for (var i = 0; i < blobs.length; i++) {
      final (center, radius) = blobs[i];
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [colors[i], colors[i].withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    final p = Paint()..color = dot;
    for (final (x, y, r) in _seeds) {
      final rise = (y - t * (r / 2.2)) % 1.0;
      final sway = math.sin(w * 2 + x * 12) * 14;
      final fade = math.sin(rise * math.pi);
      canvas.drawCircle(
        Offset(x * size.width + sway, rise * size.height),
        r,
        p..color = dot.withValues(alpha: dot.a * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.t != t || old.dot != dot || old.colors[0] != colors[0];
}

class VpOrb3D extends StatefulWidget {
  const VpOrb3D({
    super.key,
    required this.color,
    required this.accent,
    this.size = 180,
  });
  final Color color;
  final Color accent;
  final double size;
  @override
  State<VpOrb3D> createState() => _VpOrb3DState();
}

class _VpOrb3DState extends State<VpOrb3D> {
  Offset _tilt = Offset.zero;
  double _spin = 0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: MouseRegion(
      onHover: (e) => setState(
        () => _tilt = Offset(
          (e.localPosition.dx / widget.size - .5) * .8,
          (e.localPosition.dy / widget.size - .5) * .8,
        ),
      ),
      onExit: (_) => setState(() => _tilt = Offset.zero),
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => setState(() => _spin += d.delta.dx / 60),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _tilt),
          duration: VpMotion.slow,
          curve: VpMotion.curve,
          builder: (context, tilt, _) => VpLoop(
            period: const Duration(seconds: 16),
            builder: (context, t, _) => CustomPaint(
              size: Size.square(widget.size),
              painter: _OrbPainter(
                t: t,
                spin: _spin,
                tilt: tilt,
                color: widget.color,
                accent: widget.accent,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.t,
    required this.spin,
    required this.tilt,
    required this.color,
    required this.accent,
  });
  final double t, spin;
  final Offset tilt;
  final Color color, accent;

  static final List<(double, double, double)> _sphere = () {
    const n = 170;
    final golden = math.pi * (3 - math.sqrt(5));
    return List.generate(n, (i) {
      final y = 1 - (i / (n - 1)) * 2;
      final r = math.sqrt(1 - y * y);
      final a = golden * i;
      return (math.cos(a) * r, y, math.sin(a) * r);
    });
  }();

  (double, double, double) _rotate(
    (double, double, double) p,
    double yaw,
    double pitch,
  ) {
    final (x, y, z) = p;
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final x1 = x * cy + z * sy, z1 = -x * sy + z * cy;
    final cp = math.cos(pitch), sp = math.sin(pitch);
    return (x1, y * cp - z1 * sp, y * sp + z1 * cp);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = size.shortestSide * .32;
    final w = t * 2 * math.pi;
    final yaw = w + spin + tilt.dx;
    final pitch = .35 + math.sin(w) * .12 + tilt.dy;

    Offset project((double, double, double) p, double scale) {
      final (x, y, z) = p;
      final f = 2.6 / (2.6 + z);
      return c + Offset(x, y) * scale * f;
    }

    canvas.drawCircle(
      c,
      radius * 1.5,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: radius * 1.5)),
    );

    final rings = <(double, double, double)>[
      (1.15, .9, 1.0),
      (-.7, 1.75, -1.6),
    ];
    final back = <(Offset, double, Color)>[];
    final front = <(Offset, double, Color)>[];

    for (final (tiltA, scale, speed) in rings) {
      const steps = 72;
      final ringR = scale;
      for (var i = 0; i < steps; i++) {
        final a = i / steps * 2 * math.pi;
        var p = (math.cos(a) * ringR, 0.0, math.sin(a) * ringR);
        p = _rotate(p, 0, tiltA);
        p = _rotate(p, yaw * .4, pitch);
        final depth = (p.$3 + ringR) / (2 * ringR);
        final dot = (
          project(p, radius),
          .9 + (1 - depth) * 1.2,
          color.withValues(alpha: .15 + .35 * (1 - depth)),
        );
        (p.$3 > 0 ? back : front).add(dot);
      }
      final sa = w * speed * 2;
      var s = (math.cos(sa) * ringR, 0.0, math.sin(sa) * ringR);
      s = _rotate(s, 0, tiltA);
      s = _rotate(s, yaw * .4, pitch);
      final sat = (project(s, radius), 4.5, accent);
      (s.$3 > 0 ? back : front).add(sat);
    }

    final paint = Paint();
    void draw(List<(Offset, double, Color)> list) {
      for (final (o, r, col) in list) {
        canvas.drawCircle(o, r, paint..color = col);
      }
    }

    draw(back);
    final pts = [for (final p in _sphere) _rotate(p, yaw, pitch)]
      ..sort((a, b) => b.$3.compareTo(a.$3));
    for (final p in pts) {
      final depth = (1 - p.$3) / 2;
      final pulse = 1 + .06 * math.sin(w * 3 + p.$2 * 4);
      canvas.drawCircle(
        project(p, radius * pulse),
        1.1 + 2.2 * depth,
        paint..color = color.withValues(alpha: .18 + .72 * depth),
      );
    }
    draw(front);
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.t != t || old.spin != spin || old.tilt != tilt || old.color != color;
}

class VpPageTransitionsBuilder extends PageTransitionsBuilder {
  const VpPageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!VpMotion.enabled(context)) {
      return const FadeUpwardsPageTransitionsBuilder().buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final t = VpMotion.curve.transform(animation.value);
        final s = Curves.easeInOut.transform(secondaryAnimation.value);
        final k = 1 - t;
        final m = _perspective(.0011)
          ..translateByDouble(80 * k - 30 * s, 0, 0, 1)
          ..rotateY(.42 * k - .12 * s)
          ..scaleByDouble(1 - .08 * k - .05 * s, 1 - .08 * k - .05 * s, 1, 1);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: m,
            child: child,
          ),
        );
      },
    );
  }
}
