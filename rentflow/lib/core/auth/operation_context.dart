import '../../features/assignment/domain/entities/manager_assignment.dart';

/// Client-side description of who performs an operation and whose data it is.
/// Firestore Rules must independently resolve the same facts from trusted
/// assignment/profile documents; this object is never an authorization claim.
class OperationContext {
  const OperationContext._({
    required this.actorUid,
    required this.ownerUid,
    required this.role,
    required this.propertyIds,
    required this.permissions,
  });

  factory OperationContext.owner(String uid) {
    if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
    return OperationContext._(
      actorUid: uid,
      ownerUid: uid,
      role: OperationRole.owner,
      propertyIds: const {},
      permissions: const {},
    );
  }

  factory OperationContext.manager({
    required String actorUid,
    required ManagerAssignment assignment,
  }) {
    if (actorUid.isEmpty ||
        assignment.id != actorUid ||
        assignment.status != ManagerStatus.active ||
        assignment.ownerId.isEmpty ||
        assignment.assignedPropertyIds.isEmpty) {
      throw StateError(
        'Ngữ cảnh quản lý viên không hợp lệ hoặc đã bị thu hồi.',
      );
    }
    return OperationContext._(
      actorUid: actorUid,
      ownerUid: assignment.ownerId,
      role: OperationRole.manager,
      propertyIds: Set.unmodifiable(assignment.assignedPropertyIds),
      permissions: Set.unmodifiable(
        assignment.permissions.map((permission) => permission.name),
      ),
    );
  }

  final String actorUid;
  final String ownerUid;
  final OperationRole role;
  final Set<String> propertyIds;
  final Set<String> permissions;

  bool get isOwner => role == OperationRole.owner;

  bool canOperateOn(String propertyId, String permission) =>
      isOwner ||
      (propertyIds.contains(propertyId) && permissions.contains(permission));

  void require(String propertyId, String permission) {
    if (!canOperateOn(propertyId, permission)) {
      throw StateError('Không có quyền $permission với nhà trọ này.');
    }
  }
}

enum OperationRole { owner, manager }
