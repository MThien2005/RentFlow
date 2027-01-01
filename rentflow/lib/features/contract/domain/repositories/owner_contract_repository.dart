import '../entities/owner_contract.dart';

abstract interface class OwnerContractRepository {
  Future<OwnerContractDirectory> getDirectory();

  Future<OwnerContract?> getContract(String contractId);

  Future<ContractTenant?> findTenantByPhone(String phone);

  Future<String> createContract(ContractDraft draft);

  Future<void> terminateContract(ContractTerminationDraft draft);
}
