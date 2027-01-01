import '../../../auth/domain/entities/auth_user.dart';
import '../entities/manager_assignment.dart';
import '../repositories/manager_assignment_repository.dart';

/// Only an Owner may grant, revoke or change assignments; a manager can never
/// change their own permissions.
void _requireOwner(AuthUser actor) {
  if (actor.role != UserRole.owner) {
    throw const ManagerException('Chỉ chủ sở hữu mới được quản lý phân quyền.');
  }
}

/// `AuthUser.id` is the Users document ID. ManagerAssignments.owner_id is the
/// Firebase Owner UID, so production operations must use the authenticated UID
/// when the Auth repository provides it. Mock sessions may omit `authUid`.
String _ownerFirebaseUid(AuthUser actor) => actor.authUid ?? actor.id;

Future<ManagerAssignment> _owned(
  ManagerAssignmentRepository repository,
  AuthUser actor,
  String managerId,
) async {
  _requireOwner(actor);
  final manager = await repository.getManager(managerId);
  if (manager == null || manager.ownerId != _ownerFirebaseUid(actor)) {
    throw const ManagerException('Không tìm thấy quản lý viên.');
  }
  return manager;
}

class ManagerValidator {
  static String? name(String value) =>
      value.trim().length < 2 ? 'Nhập họ và tên' : null;

  static String? email(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())
      ? null
      : 'Email không hợp lệ';

  /// Optional, but must be a Vietnamese mobile number when present.
  static String? phone(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return RegExp(r'^0\d{9}$').hasMatch(text)
        ? null
        : 'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0';
  }
}

class GetManagers {
  const GetManagers(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerDirectory> call(AuthUser actor) {
    _requireOwner(actor);
    return _repository.getDirectory(_ownerFirebaseUid(actor));
  }
}

class GetManager {
  const GetManager(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(AuthUser actor, String managerId) =>
      _owned(_repository, actor, managerId);
}

class CreateManager {
  const CreateManager(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(AuthUser actor, ManagerDraft draft) async {
    _requireOwner(actor);
    final error =
        ManagerValidator.name(draft.fullName) ??
        ManagerValidator.email(draft.email) ??
        ManagerValidator.phone(draft.phone);
    if (error != null) throw ManagerException(error);
    if (draft.assignedPropertyIds.isEmpty) {
      throw const ManagerException('Chọn ít nhất một nhà trọ được phân công.');
    }
    final ownerUid = _ownerFirebaseUid(actor);
    final directory = await _repository.getDirectory(ownerUid);
    final ownedIds = {for (final property in directory.properties) property.id};
    if (!ownedIds.containsAll(draft.assignedPropertyIds)) {
      throw const ManagerException(
        'Nhà trọ được chọn không thuộc sở hữu của bạn.',
      );
    }
    return _repository.create(ownerUid, draft);
  }
}

class UpdateManagerInfo {
  const UpdateManagerInfo(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(
    AuthUser actor,
    String managerId, {
    required String fullName,
    required String email,
    required String phone,
  }) async {
    final manager = await _owned(_repository, actor, managerId);
    final error =
        ManagerValidator.name(fullName) ??
        ManagerValidator.email(email) ??
        ManagerValidator.phone(phone);
    if (error != null) throw ManagerException(error);
    return _repository.update(
      manager.copyWith(
        fullName: fullName.trim(),
        email: email.trim(),
        phone: phone.trim(),
      ),
    );
  }
}

class ChangeManagerProperty {
  const ChangeManagerProperty(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(
    AuthUser actor,
    String managerId,
    String propertyId,
  ) async {
    final manager = await _owned(_repository, actor, managerId);
    final directory = await _repository.getDirectory(_ownerFirebaseUid(actor));
    if (!directory.properties.any((p) => p.id == propertyId)) {
      throw const ManagerException('Nhà trọ không thuộc quyền sở hữu của bạn.');
    }
    return _repository.update(
      manager.copyWith(propertyId: propertyId, propertyIds: {propertyId}),
    );
  }
}

class ChangeManagerProperties {
  const ChangeManagerProperties(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(
    AuthUser actor,
    String managerId,
    Set<String> propertyIds,
  ) async {
    final manager = await _owned(_repository, actor, managerId);
    final directory = await _repository.getDirectory(_ownerFirebaseUid(actor));
    final ownedIds = {for (final property in directory.properties) property.id};
    if (!ownedIds.containsAll(propertyIds)) {
      throw const ManagerException(
        'Nhà trọ được chọn không thuộc sở hữu của bạn.',
      );
    }
    return _repository.update(
      manager.copyWith(
        propertyId: propertyIds.firstOrNull ?? '',
        propertyIds: propertyIds,
      ),
    );
  }
}

class UpdateManagerPermissions {
  const UpdateManagerPermissions(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(
    AuthUser actor,
    String managerId,
    Set<ManagerPermission> permissions,
  ) async {
    final manager = await _owned(_repository, actor, managerId);
    return _repository.update(manager.copyWith(permissions: permissions));
  }
}

class SetManagerStatus {
  const SetManagerStatus(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call(
    AuthUser actor,
    String managerId,
    ManagerStatus status,
  ) async {
    final manager = await _owned(_repository, actor, managerId);
    if (manager.status == ManagerStatus.pending &&
        status == ManagerStatus.active) {
      throw const ManagerException(
        'Quản lý viên phải kích hoạt tài khoản bằng lời mời trước.',
      );
    }
    return _repository.update(manager.copyWith(status: status));
  }
}

class UpdateOwnManagerProfile {
  const UpdateOwnManagerProfile(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAssignment> call({
    required String managerId,
    required String fullName,
    required String phone,
  }) {
    final error =
        ManagerValidator.name(fullName) ?? ManagerValidator.phone(phone);
    if (error != null) throw ManagerException(error);
    return _repository.updateOwnProfile(
      managerId: managerId,
      fullName: fullName,
      phone: phone,
    );
  }
}

/// Business-layer access check for manager-side modules: the manager must be
/// active, assigned to the property and hold the permission.
class CheckManagerAccess {
  const CheckManagerAccess(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<bool> call(
    String managerId,
    String propertyId,
    ManagerPermission permission,
  ) async {
    final manager = await _repository.getManager(managerId);
    return manager?.can(permission, propertyId) ?? false;
  }
}
