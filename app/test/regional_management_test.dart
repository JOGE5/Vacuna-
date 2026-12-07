import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/app_store.dart';
import 'package:flutter_application_1/screens/regional_screen.dart';

void main() {
  test('No hay privilegios sin sesión incluso si fixtures cambian de orden', () {
    final store = AppStore();
    addTearDown(store.dispose);
    store.users.first.role = 'Administrador';
    expect(store.signedIn, false);
    expect(store.isAdmin, false);
    expect(store.canViewPredictiveAnalysis, false);
  });
  test('CSV neutraliza fórmulas y comillas', () {
    expect(csvCell('=1+1'), '"\'=1+1"');
    expect(csvCell('  @SUM(1)'), '"\'  @SUM(1)"');
    expect(csvCell('a"b'), '"a""b"');
    expect(csvCell(3), '"3"');
  });
}
