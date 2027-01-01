import '../entities/tenant_maintenance.dart';
import '../repositories/tenant_maintenance_repository.dart';

class GetTenantMaintenanceRequests {
  const GetTenantMaintenanceRequests(this._repository);
  final TenantMaintenanceRepository _repository;

  Future<List<TenantMaintenanceRequest>> call(String tenantId) =>
      _repository.getRequests(tenantId);

  Stream<List<TenantMaintenanceRequest>> watch(String tenantId) =>
      _repository.watchRequests(tenantId);
}
