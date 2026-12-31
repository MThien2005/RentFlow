import '../entities/tenant_active_contract.dart';
import '../repositories/tenant_contract_repository.dart';

class GetActiveTenantContracts {
  const GetActiveTenantContracts(this._repository);
  final TenantContractRepository _repository;
  Future<List<TenantActiveContract>> call(String userDocumentId) =>
      _repository.getActiveContracts(userDocumentId);
}
