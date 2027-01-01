import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/maintenance/data/models/owner_repair_request_model.dart';
import 'package:rentflow/features/maintenance/domain/entities/owner_repair_request.dart';

Map<String, dynamic> _request({
  String status = 'PENDING',
  String requestId = 'request-001',
  Object? imageUrl = 'https://example.invalid/repair.jpg',
}) => {
  'request_id': requestId,
  'property_id': 'owned-property',
  'room_id': 'owned-room',
  'tenant_id': 'tenant-business-id',
  'title': 'Rò rỉ vòi nước',
  'description': 'Vòi nước bị rò rỉ.',
  'request_status': status,
  'created_at': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
  'completed_at': null,
  'resolution_note': '',
  'image_url': imageUrl,
  'manager_id': '',
};

void main() {
  group('OwnerRepairRequestModel', () {
    test(
      'maps observed fields and leaves unsupported issue type unavailable',
      () {
        final request = OwnerRepairRequestModel.fromMap(
          documentId: 'request-001',
          data: _request(),
          tenantName: 'Tenant A',
          roomCode: 'A01',
          propertyName: 'Nhà A',
        );

        expect(request.id, 'request-001');
        expect(request.code, 'request-001');
        expect(request.tenantId, 'tenant-business-id');
        expect(request.tenantName, 'Tenant A');
        expect(request.status, RepairStatus.open);
        expect(request.issueType, isNull);
        expect(request.imageUrls, ['https://example.invalid/repair.jpg']);
        expect(request.hasUnavailableImage, isFalse);
        expect(request.completedAt, isNull);
      },
    );

    test('maps persisted status and completion timestamp', () {
      final data = _request(status: 'COMPLETED')
        ..['completed_at'] = Timestamp.fromDate(DateTime.utc(2026, 12, 2));
      final request = OwnerRepairRequestModel.fromMap(
        documentId: 'request-001',
        data: data,
        tenantName: 'Tenant A',
        roomCode: 'A01',
        propertyName: 'Nhà A',
      );

      expect(request.status, RepairStatus.completed);
      expect(request.completedAt?.toUtc(), DateTime.utc(2026, 12, 2));
    });

    test('does not expose an invalid image URL as a usable image', () {
      final request = OwnerRepairRequestModel.fromMap(
        documentId: 'request-001',
        data: _request(imageUrl: 'data:image/png;base64,not-stored-here'),
        tenantName: 'Tenant A',
        roomCode: 'A01',
        propertyName: 'Nhà A',
      );

      expect(request.imageUrls, isEmpty);
      expect(request.hasUnavailableImage, isTrue);
    });

    test('maps cancellation and rejects unknown statuses or mismatched IDs', () {
      final cancelled = OwnerRepairRequestModel.fromMap(
        documentId: 'request-001',
        data: _request(status: 'CANCELLED'),
        tenantName: 'Tenant A',
        roomCode: 'A01',
        propertyName: 'Nhà A',
      );
      expect(cancelled.status, RepairStatus.cancelled);

      expect(
        () => OwnerRepairRequestModel.fromMap(
          documentId: 'request-001',
          data: _request(status: 'UNKNOWN'),
          tenantName: 'Tenant A',
          roomCode: 'A01',
          propertyName: 'Nhà A',
        ),
        throwsA(isA<OwnerRepairException>()),
      );
      expect(
        () => OwnerRepairRequestModel.fromMap(
          documentId: 'different-id',
          data: _request(),
          tenantName: 'Tenant A',
          roomCode: 'A01',
          propertyName: 'Nhà A',
        ),
        throwsA(isA<OwnerRepairException>()),
      );
    });

    test('allows only the existing Owner maintenance transitions', () {
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.open,
          RepairStatus.inProgress,
        ),
        isTrue,
      );
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.open,
          RepairStatus.rejected,
        ),
        isTrue,
      );
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.inProgress,
          RepairStatus.completed,
        ),
        isTrue,
      );
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.completed,
          RepairStatus.open,
        ),
        isFalse,
      );
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.rejected,
          RepairStatus.inProgress,
        ),
        isFalse,
      );
      expect(
        OwnerRepairRequestModel.canTransition(
          RepairStatus.cancelled,
          RepairStatus.inProgress,
        ),
        isFalse,
      );
    });
  });
}
