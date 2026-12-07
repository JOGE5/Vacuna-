import 'package:flutter/material.dart';
import '../design_system/theme.dart';

// Valores fijos del tema claro. En código nuevo usar context.vp.
const ink = Color(0xFF123D30);
const green = Color(0xFF136F40);
const mint = Color(0xFFE6F4EC);
const muted = Color(0xFF5F6A69);

/// Segunda serie de los gráficos comparativos. Elegido contra el verde de la
/// marca: separación ΔE 18,6 en deuteranopía y 14,6 en tritanopía, muy por
/// encima del mínimo, así que las dos series se distinguen sin ver el color.
const serieB = Color(0xFF6B4FA8);

ThemeData appTheme() => vpTheme(Brightness.light);

ThemeData appDarkTheme() => vpTheme(Brightness.dark);
