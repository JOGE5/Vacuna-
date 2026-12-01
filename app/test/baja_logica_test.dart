import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/app_store.dart';

/// Editar y dar de baja sin perder datos: una dosis aplicada no se borra del
/// expediente y un centro con historial no desaparece del inventario.
void main() {
  AppStore store() {
    final s = AppStore(now: () => DateTime(2026, 11, 30));
    addTearDown(s.dispose);
    return s;
  }

  group('Editar centro', () {
    test('renombrar arrastra lotes, campañas y dosis aplicadas', () {
      final s = store();
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Sur');
      final lote = s.stocks.firstWhere((e) => e.center == 'Centro Sur');
      final campana = s.campaigns.firstWhere((c) => c.center == 'Centro Sur');
      s.saveCenter(
        centro,
        name: 'Centro Calacoto',
        address: centro.address,
        phone: centro.phone,
      );
      expect(centro.name, 'Centro Calacoto');
      expect(lote.center, 'Centro Calacoto');
      expect(campana.center, 'Centro Calacoto');
    });

    test('no deja tener dos centros con el mismo nombre', () {
      final s = store();
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Sur');
      expect(
        () => s.saveCenter(
          centro,
          name: 'centro norte',
          address: centro.address,
          phone: centro.phone,
        ),
        throwsStateError,
      );
      expect(centro.name, 'Centro Sur');
    });
  });

  group('Baja de un centro', () {
    test('se niega mientras haya turnos por atender', () {
      final s = store();
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Norte');
      final dia = s.bookingDays(centro).first;
      final franja = s.bookingSlots(centro, dia).first;
      s.reserve(centro, franja, 'Rosa Mamani', 'CI 9876543', 'COVID-19');
      expect(() => s.setCenterActive(centro, false), throwsStateError);
      expect(centro.active, isTrue);
    });

    test('se niega mientras haya campañas sin finalizar', () {
      final s = store();
      final centro = s.centers.firstWhere((c) => c.name == 'Centro San Martín');
      expect(() => s.setCenterActive(centro, false), throwsStateError);
    });

    test('el centro de baja sale de lo nuevo y conserva su historial', () {
      final s = store();
      // Centro Sur: su campaña terminó hace meses y no tiene turnos.
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Sur');
      final lotes = s.stocks.where((e) => e.center == 'Centro Sur').length;
      s.setCenterActive(centro, false);
      expect(s.activeCenters.map((c) => c.name), isNot(contains('Centro Sur')));
      expect(s.centers.map((c) => c.name), contains('Centro Sur'));
      expect(
        s.stocks.where((e) => e.center == 'Centro Sur').length,
        lotes,
        reason: 'el inventario del centro no se toca',
      );
    });

    test('se puede reactivar', () {
      final s = store();
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Sur');
      s.setCenterActive(centro, false);
      s.setCenterActive(centro, true);
      expect(s.activeCenters.map((c) => c.name), contains('Centro Sur'));
    });
  });

  group('Editar paciente', () {
    test('cambia los datos y el historial sigue siendo suyo', () {
      final s = store();
      final p = s.patients.first;
      final dosis = s.vaccinations.where((v) => v.patient == p).length;
      s.savePatient(
        p,
        first: 'Lucía Fernanda',
        last: p.last,
        document: p.document,
        phone: '+591 700 11 22',
        address: p.address,
        emergency: p.emergency,
      );
      expect(p.first, 'Lucía Fernanda');
      expect(p.phone, '+591 700 11 22');
      expect(s.vaccinations.where((v) => v.patient == p).length, dosis);
    });

    test('no deja repetir el documento de otro paciente', () {
      final s = store();
      final p = s.patients.first;
      final otro = s.patients[1];
      expect(
        () => s.savePatient(
          p,
          first: p.first,
          last: p.last,
          document: otro.document,
          phone: p.phone,
          address: p.address,
          emergency: p.emergency,
        ),
        throwsStateError,
      );
      expect(p.document, isNot(otro.document));
    });
  });

  group('Baja de un paciente', () {
    test('se niega mientras tenga un turno por atender', () {
      final s = store();
      final p = s.patients.first;
      final centro = s.centers.firstWhere((c) => c.name == 'Centro Norte');
      final dia = s.bookingDays(centro).first;
      final franja = s.bookingSlots(centro, dia).first;
      s.reserve(centro, franja, p.name, p.document, 'COVID-19');
      expect(() => s.setPatientActive(p, false), throwsStateError);
      expect(p.active, isTrue);
    });

    test('el paciente de baja sale de la atención y conserva su historial', () {
      final s = store();
      final p = s.patients.first;
      final dosis = s.vaccinations.where((v) => v.patient == p).length;
      expect(dosis, greaterThan(0));
      s.setPatientActive(p, false);
      expect(s.activePatients, isNot(contains(p)));
      expect(s.patients, contains(p));
      expect(s.vaccinations.where((v) => v.patient == p).length, dosis);
      expect(
        s.selectedPatient,
        isNot(p),
        reason: 'no se queda seleccionado para registrarle una dosis',
      );
    });

    test('se puede reactivar', () {
      final s = store();
      final p = s.patients.first;
      s.setPatientActive(p, false);
      s.setPatientActive(p, true);
      expect(s.activePatients, contains(p));
    });
  });
}
