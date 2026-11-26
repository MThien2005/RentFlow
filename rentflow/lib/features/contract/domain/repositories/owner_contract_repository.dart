import '../entities/owner_contract.dart';

abstract interface class OwnerContractRepository {
  Future<OwnerContractDirectory> getDirectory();

  Future<OwnerContract?> getContract(String contractId);
}
