import '../../domain/entities/contract_termination_preview.dart';
import '../../domain/entities/contract_deletion_preview.dart';
import '../../domain/entities/owner_contract.dart';
import '../../domain/repositories/contract_termination_api_repository.dart';
import '../datasources/contract_termination_api_data_source.dart';

class HybridContractTerminationRepository
    implements ContractTerminationApiRepository {
  const HybridContractTerminationRepository(this._dataSource);
  final ContractTerminationApiDataSource _dataSource;

  @override
  Future<ContractTerminationPreview> getPreview(String contractId) =>
      _dataSource.getPreview(contractId);

  @override
  Future<void> terminate(ContractTerminationDraft draft) =>
      _dataSource.terminate(draft);

  @override
  Future<void> updateTerms(ContractTermsDraft draft) =>
      _dataSource.updateTerms(draft);

  @override
  Future<ContractDeletionPreview> getDeletionPreview(String contractId) =>
      _dataSource.getDeletionPreview(contractId);

  @override
  Future<String> deleteOrArchive(String contractId, String reason) =>
      _dataSource.deleteOrArchive(contractId, reason);
}
