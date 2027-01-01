import '../repositories/tenant_maintenance_repository.dart';

class CancelTenantMaintenanceRequest {
  const CancelTenantMaintenanceRequest(this._repository);
  final TenantMaintenanceRepository _repository;

  Future<void> call(String requestId) => _repository.cancelPending(requestId);
}
