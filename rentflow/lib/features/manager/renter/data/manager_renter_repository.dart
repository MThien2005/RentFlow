import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../renter/domain/entities/renter_records.dart';
import '../../../renter/domain/repositories/renter_repository.dart';
import '../../../renter/data/repositories/firestore_renter_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';
import '../../room/domain/repositories/manager_room_repository.dart';

/// Read-only view of the renters of the assigned property.
class ManagerRenterRepository implements RenterRepository {
  const ManagerRenterRepository(
    this._inner,
    this._access, {
    ManagerRoomRepository? rooms,
  }) : _rooms = rooms;

  final RenterRepository _inner;
  final ManagerAccess _access;
  final ManagerRoomRepository? _rooms;

  @override
  Future<RenterDirectory> getDirectory() async {
    _access.require(ManagerPermission.tenants);
    final directory = _inner is FirestoreRenterRepository && _rooms != null
        ? await _inner.getManagerDirectory(
            ownerId: _access.assignment.ownerId,
            inventory: await _rooms.getInventory(),
          )
        : await _inner.getDirectory();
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
    if (_inner is FirestoreRenterRepository && _rooms != null) {
      final inventory = await _rooms.getInventory();
      return _inner.getManagerDetail(
        ownerId: _access.assignment.ownerId,
        inventory: inventory,
        renterId: renterId,
      );
    }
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

  @override
  Future<String> removeOrArchiveRenter(String renterId) =>
      throw const ManagerException(
        'Manager không được xóa hoặc lưu trữ hồ sơ người thuê.',
      );
}
