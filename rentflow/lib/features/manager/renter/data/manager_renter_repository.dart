import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../renter/domain/entities/renter_records.dart';
import '../../../renter/domain/repositories/renter_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Read-only view of the renters of the assigned property.
class ManagerRenterRepository implements RenterRepository {
  const ManagerRenterRepository(this._inner, this._access);

  final RenterRepository _inner;
  final ManagerAccess _access;

  @override
  Future<RenterDirectory> getDirectory() async {
    _access.require(ManagerPermission.tenants);
    final directory = await _inner.getDirectory();
    return RenterDirectory(
      renters: [
        for (final renter in directory.renters)
          if (_access.owns(renter.propertyId)) renter,
      ],
      properties: [
        for (final property in directory.properties)
          if (_access.owns(property.id)) property,
      ],
      vacantRooms: const [],
    );
  }

  @override
  Future<RenterDetail?> getDetail(String renterId) async {
    _access.require(ManagerPermission.tenants);
    final detail = await _inner.getDetail(renterId);
    return detail != null && _access.owns(detail.profile.propertyId)
        ? detail
        : null;
  }

  @override
  Future<String> addRenter(RenterDraft draft) => throw const ManagerException(
    'Quản lý viên chưa được thêm người thuê trong phiên bản này.',
  );

  @override
  Future<void> updateRenter(String renterId, RenterDraft draft) =>
      throw const ManagerException(
        'Quản lý viên chưa được sửa người thuê trong phiên bản này.',
      );
}
