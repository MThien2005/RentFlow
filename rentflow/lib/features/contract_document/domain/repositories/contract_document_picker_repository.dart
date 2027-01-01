import '../entities/local_contract_document.dart';

abstract interface class ContractDocumentPickerRepository {
  Future<LocalContractDocument?> pickLocalContractDocument({
    required String ownerUid,
  });
  Future<LocalContractDocument?> loadSavedContractDocument({
    required String ownerUid,
  });
  Future<void> removeSavedContractDocument({required String ownerUid});
}
