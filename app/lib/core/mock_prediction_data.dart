/// Escenario exclusivamente visual. Sustituir esta fuente cuando exista un
/// modelo entrenado y validado; estos valores no son predicciones reales.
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
    SimulatedDay('Lunes', 'Lun', 120),
    SimulatedDay('Martes', 'Mar', 145),
    SimulatedDay('Miércoles', 'Mié', 170),
    SimulatedDay('Jueves', 'Jue', 195),
    SimulatedDay('Viernes', 'Vie', 210),
    SimulatedDay('Sábado', 'Sáb', 265),
    SimulatedDay('Domingo', 'Dom', 225),
  ];

  static int get weeklyTotal => days.fold(0, (sum, day) => sum + day.people);
  static int get dailyAverage => (weeklyTotal / days.length).round();
  static SimulatedDay get peakDay =>
      days.reduce((a, b) => a.people >= b.people ? a : b);
}
