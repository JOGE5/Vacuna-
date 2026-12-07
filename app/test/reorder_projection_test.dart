import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/reorder_projection.dart';

void main() {
  test('calcula umbral y posición con insumos explícitos', () {
    final p = ReorderProjection.calculate(meanDaily: 2.5, leadDays: 4, safety: 3,
      usable: 8, confirmedIncoming: 2, committed: 1)!;
    expect(p.threshold, 13);
    expect(p.position, 9);
    expect(p.alert, isTrue);
    expect(p.gap, 4);
  });
  test('no inventa compromisos ausentes ni admite negativos', () {
    expect(ReorderProjection.calculate(meanDaily: 1, leadDays: 2, safety: 0,
      usable: 4, confirmedIncoming: 0, committed: null), isNull);
    expect(ReorderProjection.calculate(meanDaily: -1, leadDays: 2, safety: 0,
      usable: 4, confirmedIncoming: 0, committed: 0), isNull);
  });
  test('cero confirmado es un valor válido, no dato ausente', () {
    final p = ReorderProjection.calculate(meanDaily: 0, leadDays: 0, safety: 0,
      usable: 0, confirmedIncoming: 0, committed: 0)!;
    expect(p.threshold, 0);
    expect(p.gap, 0);
    expect(p.alert, isTrue);
  });
}
