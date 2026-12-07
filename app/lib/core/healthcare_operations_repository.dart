import 'package:supabase_flutter/supabase_flutter.dart';

/// Adaptador aislado del piloto SAL-01/02/04. No emplea nombres de centro,
/// datos de AppStore ni modifica existencias locales. No habilitar para
/// pacientes reales hasta aprobar migración, permisos y protocolos.
typedef OperationalRpc = Future<Object?> Function(
  String function,
  Map<String, dynamic> params,
);

class OperationalVaccinationRequest {
  const OperationalVaccinationRequest({
    required this.operationId,
    required this.attentionId,
    required this.campaignId,
    required this.lotId,
    required this.dose,
    required this.date,
    this.nextDate,
    this.notes = '',
  });

  /// UUID estable generado y conservado por el consumidor antes del envío.
  final String operationId;
  final String attentionId;
  final int campaignId;
  final int lotId;
  final String dose;
  /// Fecha de jornada en America/La_Paz, formato YYYY-MM-DD.
  final String date;
  final String? nextDate;
  final String notes;

  Map<String, dynamic> toRpc() => {
    'p_clave': operationId,
    'p_atencion_id': attentionId,
    'p_campana_id': campaignId,
    'p_lote_id': lotId,
    'p_dosis': dose,
    'p_fecha': date,
    'p_proxima_cita': nextDate,
    'p_observaciones': notes,
  };
}

class OperationalVaccinationReceipt {
  const OperationalVaccinationReceipt({
    required this.vaccinationId,
    required this.movementId,
    required this.attentionId,
    required this.confirmedBalance,
  });

  final int vaccinationId;
  final int movementId;
  final String attentionId;
  /// Saldo después de esta operación, no necesariamente el saldo actual.
  final int confirmedBalance;
}

class HealthcareOperationsRepository {
  HealthcareOperationsRepository(this._rpc);

  factory HealthcareOperationsRepository.supabase(SupabaseClient client) =>
      HealthcareOperationsRepository(
        (function, params) async => await client.rpc(function, params: params),
      );

  final OperationalRpc _rpc;

  Future<String> openAttention({
    required String attentionId,
    required int patientId,
    required int centerId,
  }) async {
    final result = await _rpc('abrir_atencion_operativa', {
      'p_id': attentionId,
      'p_paciente_id': patientId,
      'p_centro_id': centerId,
    });
    if (result != attentionId) {
      throw StateError('No se confirmó la apertura de la atención');
    }
    return attentionId;
  }

  /// Si hay timeout, reintentar con exactamente la misma solicitud.
  /// El consumidor debe reconciliar antes de crear otra clave y no mostrar
  /// éxito ante excepción o respuesta incompleta.
  Future<OperationalVaccinationReceipt> register(
    OperationalVaccinationRequest request,
  ) async {
    final result = await _rpc(
      'registrar_vacunacion_operativa',
      request.toRpc(),
    );
    if (result is! Map) {
      throw StateError('Respuesta de vacunación no confirmada');
    }
    final vaccination = result['vacunacion_id'];
    final movement = result['movimiento_id'];
    final attention = result['atencion_id'];
    final balance = result['saldo_confirmado'];
    if (vaccination is! int ||
        vaccination <= 0 ||
        movement is! int ||
        movement <= 0 ||
        attention != request.attentionId ||
        balance is! int ||
        balance < 0) {
      throw StateError('Respuesta de vacunación no confirmada');
    }
    return OperationalVaccinationReceipt(
      vaccinationId: vaccination,
      movementId: movement,
      attentionId: request.attentionId,
      confirmedBalance: balance,
    );
  }

  Future<List<Map<String, dynamic>>> fefo({
    required int centerId,
    required int vaccineId,
  }) async {
    final result = await _rpc('lotes_fefo_operativos', {
      'p_centro_id': centerId,
      'p_vacuna_id': vaccineId,
    });
    if (result is! List) throw StateError('No se pudo consultar lotes');
    return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }
}
