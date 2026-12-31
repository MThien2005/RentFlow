import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/owner_repair_request.dart';

class OwnerRepairRequestModel {
  const OwnerRepairRequestModel._();

  static OwnerRepairRequest fromMap({
    required String documentId,
    required Map<String, dynamic> data,
    required String tenantName,
    required String roomCode,
    required String propertyName,
  }) {
    final requestId = _requiredString(data, 'request_id');
    if (requestId != documentId) {
      throw const OwnerRepairException(
        'Mã yêu cầu không khớp với tài liệu Firestore.',
      );
    }

    final status = statusFromStorage(_requiredString(data, 'request_status'));
    final imageUrl = _optionalString(data, 'image_url');
    final completedAt = _optionalDate(data, 'completed_at');
    final updatedAt = _optionalDate(data, 'updated_at');

    return OwnerRepairRequest(
      id: documentId,
      requestCode: requestId,
      tenantId: _requiredString(data, 'tenant_id'),
      tenantName: tenantName,
      roomId: _requiredString(data, 'room_id'),
      roomCode: roomCode,
      propertyId: _requiredString(data, 'property_id'),
      propertyName: propertyName,
      issueType: _optionalString(data, 'issue_type'),
      title: _requiredString(data, 'title'),
      description: _optionalString(data, 'description') ?? '',
      status: status,
      createdAt: _requiredDate(data, 'created_at'),
      managerId: _optionalString(data, 'manager_id'),
      resolutionNote: _optionalString(data, 'resolution_note'),
      updatedAt: updatedAt,
      completedAt: completedAt,
      hasUnavailableImage: imageUrl != null && !_isDisplayableUrl(imageUrl),
      imageUrls: [
        if (imageUrl != null && _isDisplayableUrl(imageUrl)) imageUrl,
      ],
    );
  }

  static String storageStatus(RepairStatus status) => switch (status) {
    RepairStatus.open => 'PENDING',
    RepairStatus.inProgress => 'PROCESSING',
    RepairStatus.completed => 'COMPLETED',
    RepairStatus.rejected => 'REJECTED',
    RepairStatus.cancelled => 'CANCELLED',
  };

  static RepairStatus statusFromStorage(String value) => switch (value) {
    'PENDING' => RepairStatus.open,
    'PROCESSING' => RepairStatus.inProgress,
    'COMPLETED' => RepairStatus.completed,
    'REJECTED' => RepairStatus.rejected,
    'CANCELLED' => RepairStatus.cancelled,
    _ => throw OwnerRepairException(
      'Trạng thái yêu cầu không được hỗ trợ: $value.',
    ),
  };

  static bool canTransition(RepairStatus current, RepairStatus next) =>
      switch (current) {
        RepairStatus.open =>
          next == RepairStatus.inProgress || next == RepairStatus.rejected,
        RepairStatus.inProgress =>
          next == RepairStatus.completed || next == RepairStatus.rejected,
        RepairStatus.completed || RepairStatus.rejected || RepairStatus.cancelled => false,
      };

  static String _requiredString(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw OwnerRepairException('Thiếu trường $key của yêu cầu sửa chữa.');
  }

  static String? _optionalString(Map<String, dynamic> data, String key) {
    if (!data.containsKey(key) || data[key] == null) return null;
    final value = data[key];
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    throw OwnerRepairException('Trường $key của yêu cầu không hợp lệ.');
  }

  static DateTime _requiredDate(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    throw OwnerRepairException('Thiếu thời gian hợp lệ ở trường $key.');
  }

  static DateTime? _optionalDate(Map<String, dynamic> data, String key) {
    if (!data.containsKey(key) || data[key] == null) return null;
    final value = data[key];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    throw OwnerRepairException('Trường $key của yêu cầu không hợp lệ.');
  }

  static bool _isDisplayableUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }
}
