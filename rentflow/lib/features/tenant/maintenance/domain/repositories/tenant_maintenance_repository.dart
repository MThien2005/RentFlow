import '../entities/tenant_maintenance.dart';

abstract interface class TenantMaintenanceRepository {
  Future<List<TenantMaintenanceRoom>> getRooms(String tenantId);

  /// Requests created by [tenantId], newest first.
  Future<List<TenantMaintenanceRequest>> getRequests(String tenantId);

  /// Returns the id of the created request. Throws
  /// [MaintenanceSubmissionException] when the request is rejected.
  Future<String> submit(MaintenanceRequestDraft draft);
}
