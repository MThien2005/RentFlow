import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../contract/domain/entities/owner_contract.dart';
import '../../../contract/domain/repositories/owner_contract_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Contracts of the assigned property only, behind the `contracts` permission.
class ManagerContractRepository implements OwnerContractRepository {
  const ManagerContractRepository(this._inner, this._access);

  final OwnerContractRepository _inner;
  final ManagerAccess _access;

  @override
  Future<OwnerContractDirectory> getDirectory() async {
    _access.require(ManagerPermission.contracts);
    final directory = await _inner.getDirectory();
    return OwnerContractDirectory(
      contracts: [
        for (final contract in directory.contracts)
          if (_access.owns(contract.propertyId)) contract,
      ],
      properties: [
        for (final property in directory.properties)
          if (_access.owns(property.id)) property,
      ],
    );
  }

  @override
  Future<OwnerContract?> getContract(String contractId) async {
    _access.require(ManagerPermission.contracts);
    final contract = await _inner.getContract(contractId);
    return contract != null && _access.owns(contract.propertyId)
        ? contract
        : null;
  }
}
