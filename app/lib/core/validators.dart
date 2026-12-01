class Validators {
  static String? required(String? v) =>
      v == null || v.trim().isEmpty ? 'Este campo es obligatorio' : null;
  static String? email(String? v) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v?.trim() ?? '')
      ? null
      : 'Introduce un correo válido';
  static String? password(String? v) =>
      (v?.length ?? 0) < 6 ? 'Usa al menos 6 caracteres' : null;
  static String? positive(String? v) => (int.tryParse(v ?? '') ?? 0) <= 0
      ? 'Introduce un entero mayor que cero'
      : null;
  static String? phone(String? v) =>
      (v?.trim().isEmpty ?? true) || RegExp(r'^\+?[\d\s-]{7,20}$').hasMatch(v!)
      ? null
      : 'Introduce un teléfono válido';
  static String? document(String? v) =>
      RegExp(r'^[\w\s-]{5,25}$').hasMatch(v?.trim() ?? '')
      ? null
      : 'Introduce un documento válido (5–25 caracteres)';

  /// Nombre de persona: nombre y apellido. El mismo criterio que ya exigía la
  /// reserva de turno, que antes no se aplicaba al crear usuarios.
  static String? fullName(String? v) {
    final e = required(v);
    if (e != null) return e;
    final partes = v!.trim().split(RegExp(r'\s+'));
    if (partes.length < 2) return 'Introduce nombre y apellido';
    return partes.any((p) => p.length < 2)
        ? 'Cada parte del nombre necesita al menos 2 letras'
        : null;
  }

  /// Texto libre con un mínimo razonable: evita guardar « a » como nombre de
  /// un centro, que luego es la clave con la que se buscan lotes y turnos.
  static String? Function(String?) text(int minimo) => (v) {
    final e = required(v);
    if (e != null) return e;
    return v!.trim().length < minimo ? 'Usa al menos $minimo caracteres' : null;
  };

  /// Teléfono obligatorio y con formato. [phone] acepta vacío porque en el
  /// registro de pacientes es opcional; aquí no lo es.
  static String? requiredPhone(String? v) => required(v) ?? phone(v);

  /// Cantidad de dosis: entera, positiva y con tope, para que un cero de más
  /// no deje el inventario en una cifra imposible.
  static String? quantity(String? v, {int maximo = 100000}) {
    final e = positive(v);
    if (e != null) return e;
    return int.parse(v!.trim()) > maximo
        ? 'Como máximo $maximo dosis por entrada'
        : null;
  }
}
