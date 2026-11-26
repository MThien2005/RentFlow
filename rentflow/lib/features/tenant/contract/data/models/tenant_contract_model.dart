import '../../domain/entities/tenant_active_contract.dart';

/// Maps a Firestore-shaped `Contracts` document to the domain entity.
class TenantContractModel {
  const TenantContractModel._();

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    // Firestore Timestamp exposes toDate(); avoids a hard SDK dependency here.
    try {
      return (value as dynamic).toDate() as DateTime;
    } catch (_) {
      throw FormatException('Ngày không hợp lệ: $value');
    }
  }

  static TenantActiveContract fromMap(
    Map<String, dynamic> doc, {
    required String tenantName,
    required String createdByName,
    required String roomCode,
    required String propertyName,
    required String address,
    required String photoAsset,
  }) {
    final status = switch (doc['contract_status']) {
      'ACTIVE' => TenantContractStatus.active,
      final other => throw FormatException('Trạng thái không hợp lệ: $other'),
    };
    return TenantActiveContract(
      id: doc['contract_id'] as String,
      code: doc['contract_id'] as String,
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
      paymentStatus: TenantPaymentStatus.paid,
    );
  }
}
