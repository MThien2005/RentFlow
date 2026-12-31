import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../contract/domain/entities/owner_contract.dart';
import '../../../contract/domain/repositories/owner_contract_repository.dart';
import '../../../contract/data/repositories/firestore_owner_contract_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';
import '../../room/domain/repositories/manager_room_repository.dart';

/// Contracts of the assigned property only, behind the `contracts` permission.
class ManagerContractRepository implements OwnerContractRepository {
  const ManagerContractRepository(
    this._inner,
    this._access, {
    ManagerRoomRepository? rooms,
  }) : _rooms = rooms;

  final OwnerContractRepository _inner;
  final ManagerAccess _access;
  final ManagerRoomRepository? _rooms;

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async =>
      throw UnsupportedError('Chức năng này chưa hỗ trợ quản lý.');

  @override
  Future<String> createContract(ContractDraft draft) async =>
      throw UnsupportedError('Chức năng này chưa hỗ trợ quản lý.');

  @override
  Future<void> terminateContract(ContractTerminationDraft draft) async =>
      throw UnsupportedError('Quản lý không được thanh lý hợp đồng.');

  @override
  Future<OwnerContractDirectory> getDirectory() async {
    _access.require(ManagerPermission.contracts);
    if (_inner is FirestoreOwnerContractRepository && _rooms != null) {
      return _inner.getManagerDirectory(
        ownerId: _access.assignment.ownerId,
        inventory: await _rooms.getInventory(),
        canReadTenantProfile: _access.can(ManagerPermission.tenants),
      );
    }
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
    if (_inner is FirestoreOwnerContractRepository && _rooms != null) {
      return _inner.getManagerContract(
        contractId: contractId,
        ownerId: _access.assignment.ownerId,
        inventory: await _rooms.getInventory(),
        canReadTenantProfile: _access.can(ManagerPermission.tenants),
      );
    }
    final contract = await _inner.getContract(contractId);
    return contract != null && _access.owns(contract.propertyId)
        ? contract
        : null;
  }
}
