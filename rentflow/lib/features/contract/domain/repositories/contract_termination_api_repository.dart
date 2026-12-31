import '../entities/contract_termination_preview.dart';
import '../entities/contract_deletion_preview.dart';
import '../entities/owner_contract.dart';

abstract interface class ContractTerminationApiRepository {
  Future<ContractTerminationPreview> getPreview(String contractId);

  Future<void> terminate(ContractTerminationDraft draft);
  Future<void> updateTerms(ContractTermsDraft draft);
  Future<ContractDeletionPreview> getDeletionPreview(String contractId);
  Future<String> deleteOrArchive(String contractId, String reason);
}
