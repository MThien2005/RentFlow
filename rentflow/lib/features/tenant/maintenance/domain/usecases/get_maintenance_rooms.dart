import '../entities/tenant_maintenance.dart';
import '../repositories/tenant_maintenance_repository.dart';

class GetMaintenanceRooms {
  const GetMaintenanceRooms(this._repository);
  final TenantMaintenanceRepository _repository;

  Future<List<TenantMaintenanceRoom>> call(String tenantId) =>
      _repository.getRooms(tenantId);
}
