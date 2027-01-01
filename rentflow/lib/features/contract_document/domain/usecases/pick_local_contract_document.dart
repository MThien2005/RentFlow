import '../entities/local_contract_document.dart';
import '../repositories/contract_document_picker_repository.dart';

class PickLocalContractDocument {
  const PickLocalContractDocument(this._repository);

  final ContractDocumentPickerRepository _repository;

  Future<LocalContractDocument?> call({required String ownerUid}) =>
      _repository.pickLocalContractDocument(ownerUid: ownerUid);

  Future<LocalContractDocument?> loadSaved({required String ownerUid}) =>
      _repository.loadSavedContractDocument(ownerUid: ownerUid);

  Future<void> removeSaved({required String ownerUid}) =>
      _repository.removeSavedContractDocument(ownerUid: ownerUid);
}
