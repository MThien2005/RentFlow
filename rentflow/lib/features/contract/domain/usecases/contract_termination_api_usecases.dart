import '../entities/contract_termination_preview.dart';
import '../entities/contract_deletion_preview.dart';
import '../entities/owner_contract.dart';
import '../repositories/contract_termination_api_repository.dart';

class GetContractTerminationPreview {
  const GetContractTerminationPreview(this._repository);
  final ContractTerminationApiRepository _repository;

  Future<ContractTerminationPreview> call(String contractId) =>
      _repository.getPreview(contractId);
}

class SubmitContractTermination {
  const SubmitContractTermination(this._repository);
  final ContractTerminationApiRepository _repository;

  Future<void> call(ContractTerminationDraft draft) =>
      _repository.terminate(draft);
}

class UpdateOwnerContractTerms {
  const UpdateOwnerContractTerms(this._repository);

  final ContractTerminationApiRepository _repository;

  Future<void> call(ContractTermsDraft draft) => _repository.updateTerms(draft);
}

class GetContractDeletionPreview {
  const GetContractDeletionPreview(this._repository);
  final ContractTerminationApiRepository _repository;
  Future<ContractDeletionPreview> call(String contractId) =>
      _repository.getDeletionPreview(contractId);
}

class DeleteOrArchiveContract {
  const DeleteOrArchiveContract(this._repository);
  final ContractTerminationApiRepository _repository;
  Future<String> call(String contractId, String reason) =>
      _repository.deleteOrArchive(contractId, reason);
}
