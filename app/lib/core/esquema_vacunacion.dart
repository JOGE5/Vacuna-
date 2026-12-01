import '../models/entities.dart';

/// Gravedad de un hallazgo de las reglas clínicas.
///
/// `bloqueo` impide guardar la dosis; `aviso` la deja guardar y queda señalada
/// para revisión. La distinción importa: en Bolivia el registro oficial es el
/// RNVe, así que la ausencia de una dosis previa en VacunaPlus no prueba que no
/// se haya aplicado, y bloquear por eso impediría atender a quien sí la tiene.
enum Gravedad { bloqueo, aviso }

class Hallazgo {
  const Hallazgo(this.codigo, this.gravedad, this.mensaje);
  final String codigo;
  final Gravedad gravedad;
  final String mensaje;
  bool get bloquea => gravedad == Gravedad.bloqueo;
}

/// Una fila del esquema de vacunación: qué exige la dosis [numero] de [vacuna].
///
/// Es un dato editable, no una constante del código: el esquema del PAI cambia
/// por resolución ministerial y el Administrador debe poder ajustarlo sin que
/// nadie recompile la app.
class ReglaDosis {
  ReglaDosis({
    required this.vacuna,
    required this.numero,
    required this.etiqueta,
    this.edadMinimaDias = 0,
    this.edadMaximaDias,
    this.intervaloMinimoDias,
    this.vigenciaDias,
  });
  final String vacuna;
  final int numero;
  String etiqueta;
  int edadMinimaDias;
  int? edadMaximaDias;

  /// Días que deben pasar desde la dosis anterior. Nulo en la primera.
  int? intervaloMinimoDias;

  /// Cada cuántos días vuelve a tocar esta dosis. Nulo si es única y no se
  /// repite nunca. La influenza es estacional: sin esto, el sistema tomaría la
  /// dosis del año pasado por un duplicado y dejaría sin vacunar a quien
  /// vuelve en la campaña siguiente.
  int? vigenciaDias;
}

/// Esquema de vacunación cargado en memoria y motor de reglas clínicas.
class EsquemaVacunacion {
  EsquemaVacunacion(this.reglas);

  /// Valores PROVISIONALES de maqueta. No son normativa verificada: la última
  /// versión publicada de «Normas y Procedimientos del PAI» que se pudo
  /// rastrear es de 2014 y el esquema vigente no está publicado en línea, así
  /// que está pedido por carta al SEDES La Paz. La app muestra este aviso en la
  /// pantalla del esquema y el informe debe declararlo.
  factory EsquemaVacunacion.provisional() => EsquemaVacunacion([
    ReglaDosis(
      vacuna: 'Influenza estacional',
      numero: 1,
      etiqueta: 'Dosis 1',
      edadMinimaDias: 180,
      vigenciaDias: 365,
    ),
    // La segunda dosis de influenza es pediátrica: solo menores de 9 años.
    ReglaDosis(
      vacuna: 'Influenza estacional',
      numero: 2,
      etiqueta: 'Dosis 2',
      edadMinimaDias: 208,
      edadMaximaDias: 3285,
      intervaloMinimoDias: 28,
      vigenciaDias: 365,
    ),
    ReglaDosis(
      vacuna: 'SRP',
      numero: 1,
      etiqueta: 'Dosis 1',
      edadMinimaDias: 365,
    ),
    ReglaDosis(
      vacuna: 'SRP',
      numero: 2,
      etiqueta: 'Dosis 2',
      edadMinimaDias: 393,
      intervaloMinimoDias: 28,
    ),
    ReglaDosis(vacuna: 'Hepatitis B', numero: 1, etiqueta: 'Dosis 1'),
    ReglaDosis(
      vacuna: 'Hepatitis B',
      numero: 2,
      etiqueta: 'Dosis 2',
      intervaloMinimoDias: 28,
    ),
    ReglaDosis(
      vacuna: 'Hepatitis B',
      numero: 3,
      etiqueta: 'Dosis 3',
      intervaloMinimoDias: 56,
    ),
    ReglaDosis(
      vacuna: 'COVID-19',
      numero: 1,
      etiqueta: 'Dosis 1',
      edadMinimaDias: 1825,
    ),
    ReglaDosis(
      vacuna: 'COVID-19',
      numero: 2,
      etiqueta: 'Dosis 2',
      edadMinimaDias: 1846,
      intervaloMinimoDias: 21,
    ),
    ReglaDosis(
      vacuna: 'COVID-19',
      numero: 3,
      etiqueta: 'Refuerzo',
      edadMinimaDias: 1966,
      intervaloMinimoDias: 120,
    ),
  ]);

  final List<ReglaDosis> reglas;

  List<String> get vacunas {
    final nombres = reglas.map((e) => e.vacuna).toSet().toList()..sort();
    return nombres;
  }

  List<ReglaDosis> para(String vacuna) =>
      reglas.where((e) => e.vacuna == vacuna).toList()
        ..sort((a, b) => a.numero.compareTo(b.numero));

  ReglaDosis? regla(String vacuna, int numero) =>
      reglas.where((e) => e.vacuna == vacuna && e.numero == numero).firstOrNull;

  /// Dosis que le toca a [paciente] de [vacuna] según lo ya registrado aquí.
  /// Nula si el esquema no contempla la vacuna o si ya está completo.
  ReglaDosis? siguienteDosis(
    Patient paciente,
    String vacuna,
    Iterable<Vaccination> historial, {
    required DateTime fecha,
  }) {
    final propias = _aplicadas(paciente, vacuna, historial);
    for (final r in para(vacuna)) {
      final previa = propias.where((e) => e.doseNumber == r.numero).lastOrNull;
      if (previa == null) return r;
      // Una dosis cuya vigencia venció vuelve a tocar.
      final vigencia = r.vigenciaDias;
      if (vigencia != null && _dias(previa.date, fecha) >= vigencia) return r;
    }
    return null;
  }

  /// Evalúa las reglas clínicas de una aplicación antes de registrarla.
  /// Devuelve la lista vacía si no hay nada que señalar.
  List<Hallazgo> evaluar({
    required Patient paciente,
    required String vacuna,
    required int numero,
    required DateTime fecha,
    required Iterable<Vaccination> historial,
  }) {
    final hallazgos = <Hallazgo>[];
    final propias = _aplicadas(paciente, vacuna, historial);
    final actual = regla(vacuna, numero);

    if (actual == null) {
      hallazgos.add(
        Hallazgo(
          'sin-esquema',
          Gravedad.aviso,
          'El esquema no define la dosis $numero de $vacuna. Queda registrada '
              'para revisión.',
        ),
      );
    }

    final previa = propias.where((e) => e.doseNumber == numero).lastOrNull;
    if (previa != null) {
      final vigencia = actual?.vigenciaDias;
      final transcurridos = _dias(previa.date, fecha);
      if (vigencia == null) {
        hallazgos.add(
          Hallazgo(
            'dosis-duplicada',
            Gravedad.bloqueo,
            'Ya consta la dosis $numero de $vacuna para ${paciente.name}, '
                'aplicada el ${_fecha(previa.date)}.',
          ),
        );
      } else if (transcurridos < vigencia) {
        hallazgos.add(
          Hallazgo(
            'revacunacion-anticipada',
            Gravedad.bloqueo,
            'La dosis del ${_fecha(previa.date)} sigue vigente: $vacuna se '
                'repite cada $vigencia días y han pasado $transcurridos.',
          ),
        );
      }
    }

    final anterior = propias
        .where((e) => e.doseNumber == numero - 1)
        .lastOrNull;
    if (numero > 1 && anterior == null) {
      hallazgos.add(
        Hallazgo(
          'dosis-previa-ausente',
          Gravedad.aviso,
          'No hay registro de la dosis ${numero - 1} de $vacuna. Puede constar '
              'en el registro oficial (RNVe): confirma con el carnet.',
        ),
      );
    }

    final intervalo = actual?.intervaloMinimoDias;
    if (intervalo != null && anterior != null) {
      final transcurridos = _dias(anterior.date, fecha);
      if (transcurridos < intervalo) {
        hallazgos.add(
          Hallazgo(
            'intervalo-minimo',
            Gravedad.bloqueo,
            'Faltan ${intervalo - transcurridos} días: entre la dosis '
                '${numero - 1} y la $numero de $vacuna deben pasar al menos '
                '$intervalo días y han pasado $transcurridos.',
          ),
        );
      }
    }

    final nacimiento = paciente.birth;
    if (nacimiento == null) {
      hallazgos.add(
        const Hallazgo(
          'sin-fecha-nacimiento',
          Gravedad.aviso,
          'La persona no tiene fecha de nacimiento, así que no se puede '
              'verificar la edad que pide el esquema.',
        ),
      );
    } else if (actual != null) {
      final edad = _dias(nacimiento, fecha);
      if (edad < actual.edadMinimaDias) {
        hallazgos.add(
          Hallazgo(
            'edad-minima',
            Gravedad.bloqueo,
            '${vacuna} ${actual.etiqueta.toLowerCase()} se aplica desde '
                '${textoEdad(actual.edadMinimaDias)} y la persona tiene '
                '${textoEdad(edad)}.',
          ),
        );
      }
      final maxima = actual.edadMaximaDias;
      if (maxima != null && edad > maxima) {
        hallazgos.add(
          Hallazgo(
            'edad-maxima',
            Gravedad.bloqueo,
            '${vacuna} ${actual.etiqueta.toLowerCase()} se aplica hasta '
                '${textoEdad(maxima)} y la persona tiene ${textoEdad(edad)}.',
          ),
        );
      }
    }
    return hallazgos;
  }

  List<Vaccination> _aplicadas(
    Patient paciente,
    String vacuna,
    Iterable<Vaccination> historial,
  ) =>
      historial
          .where(
            (e) =>
                e.vaccine == vacuna &&
                e.patient.document.toLowerCase() ==
                    paciente.document.toLowerCase(),
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  /// Diferencia en días naturales, sin que la hora del día mueva la cuenta.
  static int _dias(DateTime desde, DateTime hasta) => DateTime(
    hasta.year,
    hasta.month,
    hasta.day,
  ).difference(DateTime(desde.year, desde.month, desde.day)).inDays;

  static String _fecha(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// 180 → «6 meses»; 3285 → «9 años». Para mensajes y para la tabla del esquema.
String textoEdad(int dias) {
  if (dias <= 0) return 'el nacimiento';
  if (dias < 31) return dias == 1 ? '1 día' : '$dias días';
  if (dias < 365) {
    final meses = (dias / 30.4).round();
    return meses == 1 ? '1 mes' : '$meses meses';
  }
  var anios = dias ~/ 365;
  var resto = ((dias - anios * 365) / 30.4).round();
  // 11,8 meses redondea a 12: eso es un año más, no «1 año y 12 meses».
  if (resto >= 12) {
    anios += 1;
    resto = 0;
  }
  final base = anios == 1 ? '1 año' : '$anios años';
  return resto == 0 ? base : '$base y ${resto == 1 ? '1 mes' : '$resto meses'}';
}
