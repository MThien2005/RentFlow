import '../entities/local_contract_document.dart';

abstract interface class ContractDocumentPickerRepository {
  Future<LocalContractDocument?> pickLocalContractDocument();
}
