enum MaintenanceIssueType {
  water,
  electricity,
  airConditioner,
  doorLock,
  internet,
  other,
}

/// A room the Tenant is allowed to report an issue for (via an active contract).
class TenantMaintenanceRoom {
  const TenantMaintenanceRoom({
    required this.id,
    required this.code,
    this.propertyName = '',
  });

  final String id;
  final String code;
  final String propertyName;
}

class MaintenanceRequestDraft {
  const MaintenanceRequestDraft({
    required this.tenantId,
    required this.roomId,
    required this.issueType,
    required this.description,
    required this.imagePaths,
    this.requestId,
  });

  static const maxDescriptionLength = 500;
  static const maxImages = 5;

  final String tenantId;
  final String roomId;
  final MaintenanceIssueType issueType;
  final String description;
  final List<String> imagePaths;
  /// Stable across retries from this form, so a committed request is not
  /// duplicated when the client loses the commit response.
  final String? requestId;
}

enum MaintenanceStatus { pending, processing, completed, rejected, cancelled }

class TenantMaintenanceRequest {
  const TenantMaintenanceRequest({
    required this.id,
    required this.code,
    required this.tenantId,
    required this.roomId,
    required this.roomCode,
    required this.propertyName,
    required this.issueType,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
    this.acknowledgedAt,
    this.completedAt,
    this.imagePaths = const [],
    this.resolutionNote,
  });

  final String id;
  final String code;
  final String tenantId;
  final String roomId;
  final String roomCode;
  final String propertyName;
  final MaintenanceIssueType issueType;
  final String title;
  final String description;
  final MaintenanceStatus status;
  final DateTime createdAt;
  final DateTime? acknowledgedAt;
  final DateTime? completedAt;
  final List<String> imagePaths;
  final String? resolutionNote;

  /// Pending and processing requests are both still being handled.
  bool get inProgress =>
      status == MaintenanceStatus.pending ||
      status == MaintenanceStatus.processing;

  bool get canCancel => status == MaintenanceStatus.pending;
}

class MaintenanceSubmissionException implements Exception {
  const MaintenanceSubmissionException(this.message);
  final String message;
}
