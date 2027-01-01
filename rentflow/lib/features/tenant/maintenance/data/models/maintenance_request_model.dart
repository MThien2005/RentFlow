import '../../domain/entities/tenant_maintenance.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Shapes a draft as a `MaintenanceRequests` document, ready for Firestore.
class MaintenanceRequestModel {
  const MaintenanceRequestModel._();

  static const _issueTypes = {
    MaintenanceIssueType.water: 'water',
    MaintenanceIssueType.electricity: 'electricity',
    MaintenanceIssueType.airConditioner: 'air_conditioner',
    MaintenanceIssueType.doorLock: 'door_lock',
    MaintenanceIssueType.internet: 'internet',
    MaintenanceIssueType.other: 'other',
  };

  static Map<String, Object?> toMap(
    MaintenanceRequestDraft draft, {
    required DateTime createdAt,
  }) => {
    'tenant_id': draft.tenantId,
    'room_id': draft.roomId,
    'issue_type': _issueTypes[draft.issueType],
    'description': draft.description.trim(),
    'image_urls': List<String>.of(draft.imagePaths),
    'status': 'pending',
    'created_at': createdAt,
  };

  static TenantMaintenanceRequest fromMap({
    required String documentId,
    required Map<String, dynamic> data,
  }) {
    final issueType = _issueTypeFrom(data['issue_type']);
    final status = switch (data['request_status']) {
      'PENDING' => MaintenanceStatus.pending,
      'PROCESSING' => MaintenanceStatus.processing,
      'COMPLETED' => MaintenanceStatus.completed,
      'REJECTED' => MaintenanceStatus.rejected,
      'CANCELLED' => MaintenanceStatus.cancelled,
      final value => throw FormatException('Trạng thái sửa chữa không hợp lệ: $value'),
    };
    final createdAt = data['created_at'];
    if (createdAt is! Timestamp) {
      throw const FormatException('Thiếu thời gian tạo yêu cầu sửa chữa.');
    }
    final acknowledgedAt = data['updated_at'];
    final completedAt = data['completed_at'];
    final title = data['title'];
    final description = data['description'];
    final roomId = data['room_id'];
    final roomCode = data['room_code'];
    final propertyId = data['property_id'];
    final tenantId = data['tenant_id'];
    if (title is! String || description is! String || roomId is! String ||
        propertyId is! String || tenantId is! String) {
      throw const FormatException('Yêu cầu sửa chữa thiếu dữ liệu bắt buộc.');
    }
    return TenantMaintenanceRequest(
      id: documentId,
      code: documentId,
      tenantId: tenantId,
      roomId: roomId,
      roomCode: roomCode is String && roomCode.isNotEmpty ? roomCode : roomId,
      propertyName: '',
      issueType: issueType,
      title: title,
      description: description,
      status: status,
      createdAt: createdAt.toDate(),
      acknowledgedAt: acknowledgedAt is Timestamp ? acknowledgedAt.toDate() : null,
      completedAt: completedAt is Timestamp ? completedAt.toDate() : null,
      resolutionNote: data['resolution_note'] is String
          ? data['resolution_note'] as String
          : null,
    );
  }

  static MaintenanceIssueType _issueTypeFrom(Object? value) => switch (value) {
    'water' => MaintenanceIssueType.water,
    'electricity' => MaintenanceIssueType.electricity,
    'air_conditioner' => MaintenanceIssueType.airConditioner,
    'door_lock' => MaintenanceIssueType.doorLock,
    'internet' => MaintenanceIssueType.internet,
    'other' => MaintenanceIssueType.other,
    _ => throw const FormatException('Loại sự cố không hợp lệ.'),
  };

  static String issueTypeToStorage(MaintenanceIssueType type) =>
      _issueTypes[type]!;
}
