import '../../../room/domain/entities/room_records.dart';

export '../../../room/domain/entities/room_records.dart' show RepairStatus;

/// A `MaintenanceRequests` document joined with its room, property and tenant.
class OwnerRepairRequest {
  const OwnerRepairRequest({
    required this.id,
    required this.tenantName,
    required this.roomId,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    this.issueType,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
    this.requestCode,
    this.tenantId,
    this.managerId,
    this.resolutionNote,
    this.updatedAt,
    this.completedAt,
    this.hasUnavailableImage = false,
    this.imageUrls = const [],
  });

  final String id;
  final String tenantName;
  final String roomId;
  final String roomCode;
  final String propertyId;
  final String propertyName;
  final String? issueType;
  final String title;
  final String description;
  final RepairStatus status;
  final DateTime createdAt;
  final String? requestCode;
  final String? tenantId;
  final String? managerId;
  final String? resolutionNote;
  final DateTime? updatedAt;
  final DateTime? completedAt;
  final bool hasUnavailableImage;
  final List<String> imageUrls;

  /// Firestore's request_id is the canonical code when present. Mock records
  /// keep the existing compact YC code presentation.
  String get code {
    final persistedCode = requestCode?.trim();
    if (persistedCode != null && persistedCode.isNotEmpty) {
      return persistedCode;
    }
    final digits = id.replaceAll(RegExp(r'\D'), '');
    return 'YC${digits.padLeft(4, '0')}';
  }

  bool get isFinished =>
      status == RepairStatus.completed || status == RepairStatus.rejected ||
      status == RepairStatus.cancelled;
}

class OwnerRepairDirectory {
  const OwnerRepairDirectory({
    required this.requests,
    required this.properties,
  });

  final List<OwnerRepairRequest> requests;
  final List<({String id, String name})> properties;
}

class OwnerRepairException implements Exception {
  const OwnerRepairException(this.message);

  final String message;

  @override
  String toString() => message;
}
