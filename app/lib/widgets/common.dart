import 'dart:async';
import 'package:flutter/material.dart';
import '../design_system/tokens.dart';
import '../core/auth_service.dart';

export '../design_system/components.dart';

const gap = SizedBox(height: VpSpace.sm);

/// Ejecuta una acción que puede fallar y dice en pantalla por qué falló.
/// Devuelve `true` solo si terminó bien.
///
/// Está centralizado a propósito: repartir `try`/`catch` por veinte pantallas
/// termina en que unas avisan y otras se quedan calladas, que es el peor
/// resultado para quien está atendiendo y no sabe si el registro se guardó.
Future<bool> intentar(
  BuildContext context,
  FutureOr<void> Function() accion, {
  String? exito,
  String fallo = 'No se pudo completar la acción. Vuelve a intentarlo.',
}) async {
  try {
    await accion();
  } on AuthException catch (e) {
    if (context.mounted) toast(context, e.message);
    return false;
  } on StateError catch (e) {
    // Regla de negocio incumplida: el mensaje ya está redactado para leerse.
    if (context.mounted) toast(context, e.message);
    return false;
  } on ArgumentError catch (e) {
    if (context.mounted) toast(context, '${e.message}');
    return false;
  } catch (_) {
    // Lo inesperado (red, almacenamiento, plataforma) no deja la pantalla muda.
    if (context.mounted) toast(context, fallo);
    return false;
  }
  if (exito != null && context.mounted) toast(context, exito);
  return true;
}

class ThemeIllustration extends StatelessWidget {
  const ThemeIllustration(this.asset, {super.key, this.height, this.width});
  final String asset;
  final double? height, width;
  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      asset,
      height: height,
      width: width,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    if (!context.isDark) return image;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(VpRadius.lg),
      ),
      child: Padding(padding: const EdgeInsets.all(VpSpace.xs), child: image),
    );
  }
}

/// 1023 → «1.023». Punto como separador de miles, que es como se escribe aquí.
String numberLabel(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => '.',
);

String dateLabel(DateTime d) =>
    '${d.day} ${['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'][d.month - 1]} ${d.year}';
String shortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
void go(BuildContext context, String route) =>
    Navigator.pushNamed(context, route);
void toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
