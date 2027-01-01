import '../../domain/entities/tenant_active_contract.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Maps a Firestore-shaped `Contracts` document to the domain entity.
class TenantContractModel {
  const TenantContractModel._();

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    throw FormatException('Ngày không hợp lệ: $value');
  }

  static TenantActiveContract fromMap(
    Map<String, dynamic> doc, {
    required String contractId,
    required String tenantName,
    required String createdByName,
    required String roomCode,
    required String propertyName,
    required String address,
    required String photoAsset,
    TenantPaymentStatus paymentStatus = TenantPaymentStatus.unavailable,
  }) {
    final status = switch (doc['contract_status']) {
      'ACTIVE' => TenantContractStatus.active,
      'ENDED' => TenantContractStatus.ended,
      final other => throw FormatException('Trạng thái không hợp lệ: $other'),
    };
    final settlement = doc['deposit_settlement'];
    if (settlement != null && settlement is! Map<String, dynamic>) {
      throw const FormatException('Quyết toán tiền cọc không hợp lệ.');
    }
    final deposit = settlement as Map<String, dynamic>?;
    return TenantActiveContract(
      id: contractId,
      code: contractId,
      contractStatus: status,
      representativeTenantId: doc['representative_tenant_id'] as String,
      representativeTenantName: tenantName,
      roomId: doc['room_id'] as String,
      roomCode: roomCode,
      propertyName: propertyName,
      address: address,
      photoAsset: photoAsset,
      moveInDate: _date(doc['move_in_date'])!,
      endDate: _date(doc['end_date'])!,
      moveOutDate: _date(doc['move_out_date']),
      monthlyRent: doc['monthly_rent'] as int,
      depositAmount: doc['deposit_amount'] as int,
      signedAt: _date(doc['signed_at'])!,
      createdByName: createdByName,
      createdAt: _date(doc['created_at'])!,
      note: doc['note'] as String?,
      paymentStatus: paymentStatus,
      terminationReason: doc['termination_reason'] as String?,
      terminationNote: doc['termination_note'] as String?,
      terminatedAt: _date(doc['terminated_at']),
      depositReceivedAmount: deposit?['deposit_received_amount'] as int?,
      depositDeductionAmount: deposit?['deduction_amount'] as int?,
      depositDeductionReason: deposit?['deduction_reason'] as String?,
      depositRefundAmount: deposit?['refund_amount'] as int?,
      depositRefundConfirmed: deposit?['refund_confirmed'] as bool? ?? false,
      settlementNote: deposit?['settlement_note'] as String?,
    );
  }
}
