import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/healthcare_operations_repository.dart';

const request = OperationalVaccinationRequest(
  operationId: 'ac200000-0000-4000-8000-000000000001',
  attentionId: 'ac100000-0000-4000-8000-000000000001',
  campaignId: 3,
  lotId: 7,
  dose: 'Dosis 1',
  date: '2026-12-07',
);

Map<String, dynamic> receipt() => {
  'vacunacion_id': 12,
  'movimiento_id': 25,
  'atencion_id': request.attentionId,
  'saldo_confirmado': 0,
};

void main() {
  test('envía identificadores estables y confirma solo respuesta válida', () async {
    final repo = HealthcareOperationsRepository((name, params) async {
      expect(name, 'registrar_vacunacion_operativa');
      expect(params['p_clave'], request.operationId);
      expect(params['p_atencion_id'], request.attentionId);
      expect(params['p_campana_id'], 3);
      expect(params['p_lote_id'], 7);
      expect(params.containsKey('responsable_id'), isFalse);
      return receipt();
    });
    final result = await repo.register(request);
    expect(result.vaccinationId, 12);
    expect(result.confirmedBalance, 0);
  });

  test('reintento tras desconexión mantiene el payload y la clave', () async {
    final calls = <Map<String, dynamic>>[];
    final repo = HealthcareOperationsRepository((name, params) async {
      calls.add(Map.of(params));
      if (calls.length == 1) throw StateError('timeout sintético');
      return receipt();
    });
    await expectLater(repo.register(request), throwsStateError);
    final result = await repo.register(request);
    expect(result.movementId, 25);
    expect(calls[0], calls[1]);
  });

  test('rechaza respuestas incompletas o de otra atención', () async {
    for (final bad in [
      null,
      {'vacunacion_id': 1},
      {...receipt(), 'atencion_id': 'otra'},
      {...receipt(), 'saldo_confirmado': -1},
    ]) {
      final repo = HealthcareOperationsRepository((_, _) async => bad);
      await expectLater(repo.register(request), throwsStateError);
    }
  });

  test('apertura no devuelve éxito si el servidor no confirma el UUID', () async {
    final repo = HealthcareOperationsRepository((_, _) async => null);
    await expectLater(
      repo.openAttention(
        attentionId: request.attentionId,
        patientId: 2,
        centerId: 1,
      ),
      throwsStateError,
    );
  });
}
