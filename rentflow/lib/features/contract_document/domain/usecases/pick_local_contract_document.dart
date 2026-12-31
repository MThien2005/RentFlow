import '../entities/local_contract_document.dart';
import '../repositories/contract_document_picker_repository.dart';

class PickLocalContractDocument {
  const PickLocalContractDocument(this._repository);

  final ContractDocumentPickerRepository _repository;

  Future<LocalContractDocument?> call() =>
      _repository.pickLocalContractDocument();
}
