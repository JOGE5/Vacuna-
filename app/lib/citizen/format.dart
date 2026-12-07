const _days = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

String hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String dayShort(DateTime d) =>
    '${_days[d.weekday - 1].substring(0, 3)} ${d.day}';

String dayLong(DateTime d) =>
    '${_days[d.weekday - 1]} ${d.day} de ${_months[d.month - 1]}';

String dateRange(DateTime a, DateTime b) =>
    '${a.day} de ${_months[a.month - 1]} al ${b.day} de ${_months[b.month - 1]}';

String appointmentWhen(DateTime start) {
  final t = dayLong(start);
  return '${t[0].toUpperCase()}${t.substring(1)}, ${hhmm(start)}';
}
