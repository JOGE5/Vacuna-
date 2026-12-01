import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/validators.dart';
import 'common.dart';

/// Restricciones de tecleo. Impiden escribir lo que de todas formas sería
/// inválido, en vez de dejar escribirlo y rechazarlo al guardar.
class Formatos {
  /// Nombre de persona: ni cifras ni símbolos. Se filtra por exclusión para
  /// no perder tildes ni la ñ.
  static final nombre = [
    FilteringTextInputFormatter.deny(RegExp(r'[0-9_<>@#$%^*=\\|{}\[\]~`]')),
  ];

  /// Texto libre con cifras: direcciones («Av. Arce 1250») y nombres de
  /// centro, que pueden llevar número.
  static final textoLibre = [
    FilteringTextInputFormatter.deny(RegExp(r'[_<>@#$%^*=\\|{}\[\]~`]')),
  ];
  static final digitos = [FilteringTextInputFormatter.digitsOnly];
  static final telefono = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]')),
  ];

  /// Documento: letras y cifras con espacios y guiones, como «CI 6842917».
  static final documento = [
    FilteringTextInputFormatter.allow(RegExp(r'[\w\s-]')),
  ];

  /// Lote: como lo imprime el envase, en mayúsculas.
  static final lote = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
  ];
}

/// Configuración de un campo dentro de [editorDialog]: qué se puede teclear,
/// cuánto, con qué teclado y qué se exige al guardar.
class CampoEditor {
  const CampoEditor({
    this.validator,
    this.keyboard,
    this.formatters,
    this.maxLength,
    this.capitalization = TextCapitalization.none,
  });
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final int? maxLength;
  final TextCapitalization capitalization;
}

class InputField extends StatelessWidget {
  const InputField(
    this.label,
    this.controller, {
    super.key,
    this.validator = Validators.required,
    this.icon,
    this.keyboard,
    this.lines = 1,
    this.obscure = false,
    this.focusNode,
    this.maxLength,
    this.formatters,
    this.capitalization = TextCapitalization.none,
    this.showCounter = false,
  });
  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final IconData? icon;
  final TextInputType? keyboard;
  final int lines;
  final bool obscure;
  final FocusNode? focusNode;
  final int? maxLength;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalization;

  /// El contador «12/40» solo aporta en los campos largos; en los cortos es
  /// ruido y además ocupa una línea extra bajo cada campo.
  final bool showCounter;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
        const SizedBox(height: 5),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          validator: validator,
          keyboardType: keyboard,
          maxLines: lines,
          obscureText: obscure,
          maxLength: maxLength,
          inputFormatters: formatters,
          textCapitalization: capitalization,
          decoration: InputDecoration(
            prefixIcon: icon == null ? null : Icon(icon, size: 20),
            counterText: maxLength != null && !showCounter ? '' : null,
          ),
        ),
      ],
    ),
  );
}

class SelectField extends StatelessWidget {
  const SelectField(
    this.label,
    this.items,
    this.value,
    this.onChanged, {
    super.key,
    this.required = true,
  });
  final String label;
  final List<String> items;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool required;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<String>(
          initialValue: items.contains(value) ? value : null,
          isExpanded: true,
          decoration: const InputDecoration(),
          hint: Text(
            'Seleccionar ${label.toLowerCase()}',
            style: const TextStyle(fontSize: 12),
          ),
          items: items
              .toSet()
              .map(
                (e) => DropdownMenuItem(
                  value: e,
                  child: Text(
                    e,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
          validator: required ? Validators.required : null,
        ),
      ],
    ),
  );
}

class DateField extends StatelessWidget {
  const DateField(
    this.label,
    this.value,
    this.onChanged, {
    super.key,
    this.last,
    this.first,
    this.validator,
  });
  final String label;
  final DateTime? value, last, first;
  final ValueChanged<DateTime> onChanged;
  final String? Function(DateTime?)? validator;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: FormField<DateTime>(
      initialValue: value,
      validator: validator ?? (v) => v == null ? 'Selecciona una fecha' : null,
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          InkWell(
            onTap: () async {
              final start = first ?? DateTime(1900),
                  end = last ?? DateTime(2100);
              final initial = value ?? DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: initial.isBefore(start)
                    ? start
                    : initial.isAfter(end)
                    ? end
                    : initial,
                firstDate: start,
                lastDate: end,
              );
              if (d != null) {
                state.didChange(d);
                onChanged(d);
              }
            },
            child: InputDecorator(
              decoration: InputDecoration(
                errorText: state.errorText,
                suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
              ),
              child: Text(
                value == null ? 'Seleccionar fecha' : dateLabel(value!),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
