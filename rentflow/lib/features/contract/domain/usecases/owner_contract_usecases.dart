import '../entities/owner_contract.dart';
import '../repositories/owner_contract_repository.dart';

class GetOwnerContracts {
  const GetOwnerContracts(this._repository);

  final OwnerContractRepository _repository;

  Future<OwnerContractDirectory> call() => _repository.getDirectory();
}

class GetOwnerContract {
  const GetOwnerContract(this._repository);

  final OwnerContractRepository _repository;

  Future<OwnerContract?> call(String contractId) =>
      _repository.getContract(contractId);
}

class TerminateOwnerContract {
  const TerminateOwnerContract(this._repository);

  final OwnerContractRepository _repository;

  Future<void> call(ContractTerminationDraft draft) =>
      _repository.terminateContract(draft);
}
