import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/maintenance/data/models/owner_repair_request_model.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/tenant/maintenance/data/models/maintenance_request_model.dart';
import 'package:rentflow/features/tenant/maintenance/domain/entities/tenant_maintenance.dart';

void main() {
  test('cancelled maintenance is historical and cannot be cancelled again', () {
    final now = Timestamp.fromDate(DateTime(2026, 12, 29));
    final tenantRequest = MaintenanceRequestModel.fromMap(
      documentId: 'request-1',
      data: {
        'request_id': 'request-1', 'tenant_id': 'tenant-1',
        'room_id': 'room-1', 'property_id': 'property-1',
        'issue_type': 'water', 'title': 'Nước', 'description': 'Rò nước',
        'request_status': 'CANCELLED', 'created_at': now,
      },
    );
    expect(tenantRequest.status, MaintenanceStatus.cancelled);
    expect(tenantRequest.canCancel, isFalse);
    expect(tenantRequest.inProgress, isFalse);

    expect(
      OwnerRepairRequestModel.statusFromStorage('CANCELLED'),
      RepairStatus.cancelled,
    );
    expect(
      OwnerRepairRequestModel.canTransition(
        RepairStatus.cancelled,
        RepairStatus.inProgress,
      ),
      isFalse,
    );
  });
}
