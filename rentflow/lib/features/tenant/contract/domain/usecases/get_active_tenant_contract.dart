import '../entities/tenant_active_contract.dart';
import '../repositories/tenant_contract_repository.dart';

class GetActiveTenantContract {
  const GetActiveTenantContract(this._repository);
  final TenantContractRepository _repository;

  Future<TenantActiveContract?> call(String tenantId) =>
      _repository.getActiveContract(tenantId);
}
