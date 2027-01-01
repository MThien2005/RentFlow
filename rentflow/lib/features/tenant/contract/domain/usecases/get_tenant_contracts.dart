import '../entities/tenant_active_contract.dart';
import '../repositories/tenant_contract_repository.dart';

class GetTenantContracts {
  const GetTenantContracts(this._repository);

  final TenantContractRepository _repository;

  Future<TenantContractsOverview> call(String userDocumentId) =>
      _repository.getContracts(userDocumentId);
}
