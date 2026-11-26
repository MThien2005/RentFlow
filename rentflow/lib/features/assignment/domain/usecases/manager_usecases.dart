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

Future<ManagerAssignment> _owned(
  ManagerAssignmentRepository repository,
  AuthUser actor,
  String managerId,
) async {
  _requireOwner(actor);
  final manager = await repository.getManager(managerId);
  if (manager == null || manager.ownerId != actor.id) {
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
    return _repository.getDirectory(actor.id);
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
    if (draft.propertyId == null) {
      throw const ManagerException('Chọn nhà trọ được phân công.');
    }
    return _repository.create(actor.id, draft);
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
    final directory = await _repository.getDirectory(actor.id);
    if (!directory.properties.any((p) => p.id == propertyId)) {
      throw const ManagerException('Nhà trọ không thuộc quyền sở hữu của bạn.');
    }
    return _repository.update(manager.copyWith(propertyId: propertyId));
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
    return _repository.update(manager.copyWith(status: status));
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
