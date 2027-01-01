import '../entities/tenant_dashboard.dart';

abstract interface class TenantDashboardRepository {
  Future<List<TenantDashboard>> getDashboards(String userDocumentId);
  Future<TenantDashboard?> getDashboard(String tenantId);
  Future<bool> hasLinkedProfile(String userDocumentId);
}
