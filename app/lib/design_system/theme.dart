import 'package:flutter/material.dart';
import 'motion.dart';
import 'tokens.dart';

const vpFontFamily = 'VacunaSans';

TextTheme vpTextTheme(VpColors c) => TextTheme(
  displaySmall: TextStyle(
    fontSize: 32,
    height: 1.15,
    fontWeight: FontWeight.w800,
    color: c.text,
  ),
  headlineSmall: TextStyle(
    fontSize: 26,
    height: 1.2,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  titleLarge: TextStyle(
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  titleMedium: TextStyle(
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  titleSmall: TextStyle(
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: c.text),
  bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: c.text),
  bodySmall: TextStyle(fontSize: 12, height: 1.35, color: c.textMuted),
  labelLarge: TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  labelMedium: TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.bold,
    color: c.text,
  ),
  labelSmall: TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: c.textMuted,
  ),
);

ThemeData vpTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? VpColors.dark : VpColors.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: VpColors.light.brand,
        brightness: brightness,
      ).copyWith(
        primary: c.brand,
        onPrimary: c.onBrand,
        primaryContainer: c.brandSubtle,
        onPrimaryContainer: c.onBrandSubtle,
        secondary: c.brand,
        onSecondary: c.onBrand,
        secondaryContainer: c.brandSubtle,
        onSecondaryContainer: c.onBrandSubtle,
        surface: c.surface,
        onSurface: c.text,
        onSurfaceVariant: c.textMuted,
        surfaceContainerLowest: c.surface,
        surfaceContainerLow: c.surface,
        surfaceContainer: c.surfaceSubtle,
        surfaceContainerHigh: c.surfaceSubtle,
        surfaceContainerHighest: c.surfaceSubtle,
        outline: c.borderStrong,
        outlineVariant: c.border,
        error: c.danger.icon,
        onError: brightness == Brightness.dark ? c.background : Colors.white,
        errorContainer: c.danger.container,
        onErrorContainer: c.danger.onContainer,
      );
  final text = vpTextTheme(c).apply(fontFamily: vpFontFamily);
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(VpRadius.md),
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(VpRadius.md),
        borderSide: BorderSide(color: color, width: width),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: vpFontFamily,
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.background,
    canvasColor: c.surface,
    dividerColor: c.border,
    textTheme: text,
    iconTheme: IconThemeData(color: c.text, size: VpSize.iconLg),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
    ),
    dividerTheme: DividerThemeData(color: c.border, space: 1),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VpRadius.lg),
        side: BorderSide(color: c.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: VpSpace.sm,
        vertical: VpSpace.sm,
      ),
      labelStyle: TextStyle(fontFamily: vpFontFamily, color: c.textMuted),
      hintStyle: TextStyle(fontFamily: vpFontFamily, color: c.textMuted),
      helperStyle: text.bodySmall,
      errorStyle: TextStyle(
        fontFamily: vpFontFamily,
        color: c.danger.icon,
        fontSize: 12,
      ),
      prefixIconColor: c.textMuted,
      suffixIconColor: c.textMuted,
      border: field(c.borderStrong),
      enabledBorder: field(c.borderStrong),
      focusedBorder: field(c.brand, 2),
      errorBorder: field(c.danger.icon),
      focusedErrorBorder: field(c.danger.icon, 2),
      disabledBorder: field(c.border),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        shadowColor: Colors.transparent,
        backgroundColor: c.brand,
        foregroundColor: c.onBrand,
        disabledBackgroundColor: c.border,
        disabledForegroundColor: c.textMuted,
        minimumSize: const Size(VpSize.touch, VpSize.touch),
        textStyle: const TextStyle(
          fontFamily: vpFontFamily,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
        shape: shape,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.brand,
        foregroundColor: c.onBrand,
        minimumSize: const Size(VpSize.touch, VpSize.touch),
        textStyle: const TextStyle(
          fontFamily: vpFontFamily,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.brand,
        minimumSize: const Size(VpSize.touch, VpSize.touch),
        side: BorderSide(color: c.brand),
        textStyle: const TextStyle(
          fontFamily: vpFontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.brand,
        minimumSize: const Size(VpSize.touch, VpSize.touch),
        textStyle: const TextStyle(
          fontFamily: vpFontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(VpSize.touch, VpSize.touch),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.brandSubtle,
      side: BorderSide(color: c.borderStrong),
      labelStyle: TextStyle(
        fontFamily: vpFontFamily,
        color: c.text,
        fontSize: 14,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: vpFontFamily,
        color: c.onBrandSubtle,
        fontWeight: FontWeight.bold,
      ),
      checkmarkColor: c.onBrandSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VpRadius.pill),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.brand,
      textColor: c.text,
      subtitleTextStyle: text.bodySmall,
      minVerticalPadding: VpSpace.xs,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onBrand : c.borderStrong,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.brand : c.surfaceSubtle,
      ),
      trackOutlineColor: WidgetStateProperty.all(c.borderStrong),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.brand,
      linearTrackColor: c.chartTrack,
      circularTrackColor: c.chartTrack,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: TextStyle(
        fontFamily: vpFontFamily,
        color: c.background,
        fontSize: 14,
      ),
      actionTextColor: brightness == Brightness.dark
          ? VpColors.light.brand
          : VpColors.dark.brand,
      shape: shape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      titleTextStyle: text.titleMedium,
      contentTextStyle: text.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VpRadius.lg),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      showDragHandle: true,
      dragHandleColor: c.borderStrong,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: c.text,
        borderRadius: BorderRadius.circular(VpRadius.sm),
      ),
      textStyle: TextStyle(
        fontFamily: vpFontFamily,
        color: c.background,
        fontSize: 12,
      ),
    ),
    focusColor: c.brand.withValues(alpha: .16),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values)
          p: const VpPageTransitionsBuilder(),
      },
    ),
  );
}

class VpKeepLight extends StatelessWidget {
  const VpKeepLight({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Theme(data: vpTheme(Brightness.light), child: child);
}
