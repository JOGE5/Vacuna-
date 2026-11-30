/// Escenario exclusivamente visual. Sustituir esta fuente cuando exista un
/// modelo entrenado y validado; estos valores no son predicciones reales.
///
/// Las magnitudes son ilustrativas de un punto de vacunación, pero la forma de
/// la semana sigue el patrón real de la serie nacional de dosis diarias
/// (Bolivia, 3/2/2021 a 7/10/2022, 589 días): de lunes a viernes la afluencia
/// ronda el 125 % del promedio, el sábado cae al 47 % y el domingo al 25 %.
/// Fuente: Our World in Data / Ministerio de Salud, serie `daily_vaccinations_raw`.
class SimulatedDay {
  const SimulatedDay(this.name, this.shortName, this.people);

  final String name;
  final String shortName;
  final int people;
}

class SimulatedPrediction {
  const SimulatedPrediction._();

  static const center = 'Centro San Martín';
  static const days = <SimulatedDay>[
    SimulatedDay('Lunes', 'Lun', 189),
    SimulatedDay('Martes', 'Mar', 193),
    SimulatedDay('Miércoles', 'Mié', 189),
    SimulatedDay('Jueves', 'Jue', 185),
    SimulatedDay('Viernes', 'Vie', 186),
    SimulatedDay('Sábado', 'Sáb', 70),
    SimulatedDay('Domingo', 'Dom', 37),
  ];

  static int get weeklyTotal => days.fold(0, (sum, day) => sum + day.people);
  static int get dailyAverage => (weeklyTotal / days.length).round();
  static SimulatedDay get peakDay =>
      days.reduce((a, b) => a.people >= b.people ? a : b);
}
