import 'package:flutter/material.dart';

abstract final class VpSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract final class VpRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

abstract final class VpSize {
  static const double touch = 48;
  static const double iconSm = 16;
  static const double icon = 20;
  static const double iconLg = 24;

  static const double content = 540;
}

enum VpTone {
  brand(Icons.info_outline),
  success(Icons.check_circle_outline),
  info(Icons.info_outline),
  warning(Icons.warning_amber_outlined),
  danger(Icons.block),
  offline(Icons.cloud_off_outlined),
  neutral(Icons.circle_outlined);

  const VpTone(this.icon);
  final IconData icon;
}

@immutable
class VpToneColors {
  const VpToneColors({
    required this.container,
    required this.onContainer,
    required this.icon,
    required this.border,
  });
  final Color container, onContainer, icon, border;

  static VpToneColors lerp(VpToneColors a, VpToneColors b, double t) =>
      VpToneColors(
        container: Color.lerp(a.container, b.container, t)!,
        onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
        icon: Color.lerp(a.icon, b.icon, t)!,
        border: Color.lerp(a.border, b.border, t)!,
      );
}

@immutable
class VpColors extends ThemeExtension<VpColors> {
  const VpColors({
    required this.brand,
    required this.onBrand,
    required this.brandSubtle,
    required this.onBrandSubtle,
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.success,
    required this.info,
    required this.warning,
    required this.danger,
    required this.offline,
    required this.chartSecondary,
    required this.chartTrack,
    required this.shadow,
  });

  final Color brand, onBrand;

  final Color brandSubtle, onBrandSubtle;

  final Color background, surface, surfaceSubtle;

  final Color border, borderStrong;

  final Color text, textMuted;

  final VpToneColors success, info, warning, danger, offline;

  final Color chartSecondary, chartTrack;
  final Color shadow;

  VpToneColors tone(VpTone tone) => switch (tone) {
    VpTone.brand => VpToneColors(
      container: brandSubtle,
      onContainer: onBrandSubtle,
      icon: brand,
      border: brandSubtle,
    ),
    VpTone.success => success,
    VpTone.info => info,
    VpTone.warning => warning,
    VpTone.danger => danger,
    VpTone.offline => offline,
    VpTone.neutral => VpToneColors(
      container: surfaceSubtle,
      onContainer: text,
      icon: textMuted,
      border: border,
    ),
  };

  static const light = VpColors(
    brand: Color(0xFF136F40),
    onBrand: Color(0xFFFFFFFF),
    brandSubtle: Color(0xFFE6F4EC),
    onBrandSubtle: Color(0xFF0B4F2C),
    background: Color(0xFFF7FBF9),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF0F5F2),
    border: Color(0xFFDDE5E1),
    borderStrong: Color(0xFF6F807A),
    text: Color(0xFF123D30),
    textMuted: Color(0xFF5F6A69),
    success: VpToneColors(
      container: Color(0xFFE6F4EC),
      onContainer: Color(0xFF0B4F2C),
      icon: Color(0xFF136F40),
      border: Color(0xFF9CCFB2),
    ),
    info: VpToneColors(
      container: Color(0xFFE7F0FA),
      onContainer: Color(0xFF0B3F6B),
      icon: Color(0xFF1B5E9E),
      border: Color(0xFFA9C7E6),
    ),
    warning: VpToneColors(
      container: Color(0xFFFFF3DF),
      onContainer: Color(0xFF5E3A00),
      icon: Color(0xFF8A5300),
      border: Color(0xFFE8C48A),
    ),
    danger: VpToneColors(
      container: Color(0xFFFCE9E7),
      onContainer: Color(0xFF7A1F15),
      icon: Color(0xFFA3271A),
      border: Color(0xFFE3A49C),
    ),
    offline: VpToneColors(
      container: Color(0xFFECEFEE),
      onContainer: Color(0xFF2F3B37),
      icon: Color(0xFF4F5D58),
      border: Color(0xFFC3CCC8),
    ),
    chartSecondary: Color(0xFF6B4FA8),
    chartTrack: Color(0xFFE7E7E7),
    shadow: Color(0x0D123D30),
  );

  static const dark = VpColors(
    brand: Color(0xFF6CCF97),
    onBrand: Color(0xFF00391C),
    brandSubtle: Color(0xFF1D3B2C),
    onBrandSubtle: Color(0xFFB6EFCB),
    background: Color(0xFF0E1714),
    surface: Color(0xFF15211D),
    surfaceSubtle: Color(0xFF1C2B26),
    border: Color(0xFF2C3D37),
    borderStrong: Color(0xFF7A8E87),
    text: Color(0xFFE4F0EA),
    textMuted: Color(0xFFA6B7B0),
    success: VpToneColors(
      container: Color(0xFF1D3B2C),
      onContainer: Color(0xFFB6EFCB),
      icon: Color(0xFF6CCF97),
      border: Color(0xFF2F5C44),
    ),
    info: VpToneColors(
      container: Color(0xFF15304A),
      onContainer: Color(0xFFB5D9FF),
      icon: Color(0xFF8CC4FF),
      border: Color(0xFF2A4E70),
    ),
    warning: VpToneColors(
      container: Color(0xFF3A2B0F),
      onContainer: Color(0xFFFFDDA6),
      icon: Color(0xFFF4B860),
      border: Color(0xFF6A5020),
    ),
    danger: VpToneColors(
      container: Color(0xFF43201B),
      onContainer: Color(0xFFFFB4A8),
      icon: Color(0xFFFF8A7A),
      border: Color(0xFF7A3A31),
    ),
    offline: VpToneColors(
      container: Color(0xFF26302D),
      onContainer: Color(0xFFD3DCD8),
      icon: Color(0xFFA6B7B0),
      border: Color(0xFF3E4C47),
    ),
    chartSecondary: Color(0xFFB9A3E3),
    chartTrack: Color(0xFF2C3A35),
    shadow: Color(0x00000000),
  );

  static const mapOpen = Color(0xFF136F40);
  static const mapClosed = Color(0xFF5F6A69);

  @override
  VpColors copyWith() => this;

  @override
  VpColors lerp(VpColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    VpToneColors k(VpToneColors a, VpToneColors b) =>
        VpToneColors.lerp(a, b, t);
    return VpColors(
      brand: c(brand, other.brand),
      onBrand: c(onBrand, other.onBrand),
      brandSubtle: c(brandSubtle, other.brandSubtle),
      onBrandSubtle: c(onBrandSubtle, other.onBrandSubtle),
      background: c(background, other.background),
      surface: c(surface, other.surface),
      surfaceSubtle: c(surfaceSubtle, other.surfaceSubtle),
      border: c(border, other.border),
      borderStrong: c(borderStrong, other.borderStrong),
      text: c(text, other.text),
      textMuted: c(textMuted, other.textMuted),
      success: k(success, other.success),
      info: k(info, other.info),
      warning: k(warning, other.warning),
      danger: k(danger, other.danger),
      offline: k(offline, other.offline),
      chartSecondary: c(chartSecondary, other.chartSecondary),
      chartTrack: c(chartTrack, other.chartTrack),
      shadow: c(shadow, other.shadow),
    );
  }
}

extension VpContext on BuildContext {
  VpColors get vp => Theme.of(this).extension<VpColors>() ?? VpColors.light;

  TextTheme get vpText => Theme.of(this).textTheme;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
