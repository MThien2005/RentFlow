import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../maintenance/domain/entities/owner_repair_request.dart';
import '../../../maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Repair requests of the assigned property, behind the `maintenance`
/// permission.
class ManagerMaintenanceRepository implements OwnerMaintenanceRepository {
  const ManagerMaintenanceRepository(this._inner, this._access);

  final OwnerMaintenanceRepository _inner;
  final ManagerAccess _access;

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    _access.require(ManagerPermission.maintenance);
    final directory = await _inner.getDirectory();
    return OwnerRepairDirectory(
      requests: [
        for (final request in directory.requests)
          if (_access.owns(request.propertyId)) request,
      ],
      properties: [
        for (final property in directory.properties)
          if (_access.owns(property.id)) property,
      ],
    );
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    _access.require(ManagerPermission.maintenance);
    final request = await _inner.getRequest(requestId);
    return request != null && _access.owns(request.propertyId) ? request : null;
  }

  @override
  Future<void> updateStatus(String requestId, RepairStatus status) async {
    if (await getRequest(requestId) == null) {
      throw const OwnerRepairException('Yêu cầu không thuộc nhà trọ của bạn.');
    }
    return _inner.updateStatus(requestId, status);
  }
}
