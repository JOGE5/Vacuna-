/// Cálculo de planificación, no prescripción ni cantidad definitiva de pedido.
/// Todos los valores deben proceder de una ventana y política verificadas;
/// las dosis comprometidas no se incluyen de nuevo en el stock utilizable.
class ReorderProjection {
  const ReorderProjection._(this.threshold, this.position);
  final double threshold;
  final int position;
  bool get alert => position <= threshold;
  int get gap => alert ? (threshold - position).ceil() : 0;

  static ReorderProjection? calculate({
    required double? meanDaily,
    required int? leadDays,
    required int? safety,
    required int? usable,
    required int? confirmedIncoming,
    required int? committed,
  }) {
    if (meanDaily == null || !meanDaily.isFinite || meanDaily < 0 ||
        leadDays == null || safety == null || usable == null ||
        confirmedIncoming == null || committed == null ||
        [leadDays, safety, usable, confirmedIncoming, committed].any((n) => n < 0)) {
      return null;
    }
    final threshold = meanDaily * leadDays + safety;
    if (!threshold.isFinite) return null;
    return ReorderProjection._(threshold, usable + confirmedIncoming - committed);
  }
}
