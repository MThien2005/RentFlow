import '../entities/tenant_dashboard.dart';

abstract interface class TenantDashboardRepository {
  Future<TenantDashboard> getDashboard(String tenantId);
}
