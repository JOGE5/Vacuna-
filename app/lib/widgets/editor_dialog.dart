import 'package:flutter/material.dart';
import '../core/validators.dart';
import 'form_fields.dart';

/// Diálogo de alta y edición. [validators] y [keyboards] se indican por campo:
/// antes el validador se adivinaba comparando el texto de la etiqueta, así que
/// cualquier campo nuevo entraba con la validación mínima sin que se notara.
Future<Map<String, String>?> editorDialog(
  BuildContext context,
  String title,
  List<String> fields, {
  Map<String, String> initial = const {},
  Map<String, String? Function(String?)> validators = const {},
  Map<String, TextInputType> keyboards = const {},
}) async {
  final key = GlobalKey<FormState>();
  // Un segundo toque en «Guardar» cerraría también la pantalla de abajo.
  var cerrando = false;
  final controllers = {
    for (final f in fields) f: TextEditingController(text: initial[f] ?? ''),
  };
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: fields
                  .map(
                    (f) => InputField(
                      f,
                      controllers[f]!,
                      keyboard: keyboards[f],
                      validator: validators[f] ?? Validators.required,
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            if (cerrando || !key.currentState!.validate()) return;
            cerrando = true;
            Navigator.pop(c, {
              for (final f in fields) f: controllers[f]!.text.trim(),
            });
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  // La animación de cierre termina antes de liberar los controladores.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  for (final controller in controllers.values) {
    controller.dispose();
  }
  return result;
}
