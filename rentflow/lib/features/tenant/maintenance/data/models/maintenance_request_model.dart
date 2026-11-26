import '../../domain/entities/tenant_maintenance.dart';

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
}
