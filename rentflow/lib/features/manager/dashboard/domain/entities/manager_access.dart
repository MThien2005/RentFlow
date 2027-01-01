import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../../core/auth/operation_context.dart';

/// What a signed-in Manager may reach: one assigned property and the
/// permission groups the Owner granted.
class ManagerAccess {
  const ManagerAccess({required this.assignment, required this.propertyName});

  final ManagerAssignment assignment;
  final String propertyName;

  String get propertyId => assignment.propertyId;
  Set<String> get propertyIds => assignment.assignedPropertyIds;

  OperationContext operationContext(String actorUid) =>
      OperationContext.manager(actorUid: actorUid, assignment: assignment);

  bool can(ManagerPermission permission) =>
      assignment.can(permission, propertyId);

  bool canForProperty(ManagerPermission permission, String forPropertyId) =>
      assignment.can(permission, forPropertyId);

  bool get canReadRoomRecords =>
      can(ManagerPermission.rooms) || can(ManagerPermission.utilityReadings);

  bool owns(String propertyId) => propertyIds.contains(propertyId);

  /// Throws when the permission is missing, regardless of what the UI shows.
  void require(ManagerPermission permission) {
    final context = operationContext(assignment.id);
    if (!context.canOperateOn(propertyId, permission.name)) {
      throw ManagerException(
        'Bạn chưa được cấp quyền "${permission.title}" cho nhà trọ này.',
      );
    }
  }
}

enum ManagerAccessDenial { notFound, noProperty, pending, suspended, revoked }

sealed class ManagerAccessResult {
  const ManagerAccessResult();
}

final class ManagerAccessGranted extends ManagerAccessResult {
  const ManagerAccessGranted(this.access);

  final ManagerAccess access;
}

final class ManagerAccessDenied extends ManagerAccessResult {
  const ManagerAccessDenied(this.reason);

  final ManagerAccessDenial reason;

  String get title => switch (reason) {
    ManagerAccessDenial.notFound => 'Chưa có phân công',
    ManagerAccessDenial.noProperty => 'Chưa có nhà trọ được giao',
    ManagerAccessDenial.pending => 'Tài khoản chưa được kích hoạt',
    ManagerAccessDenial.suspended => 'Tài khoản đã bị tạm khóa',
    ManagerAccessDenial.revoked => 'Lời mời đã bị thu hồi',
  };

  String get message => switch (reason) {
    ManagerAccessDenial.notFound =>
      'Tài khoản này chưa có phân công quản lý nào. Vui lòng liên hệ chủ nhà.',
    ManagerAccessDenial.noProperty =>
      'Chủ nhà chưa giao nhà trọ nào cho bạn hoặc nhà trọ đã bị xóa.',
    ManagerAccessDenial.pending =>
      'Chủ nhà cần kích hoạt tài khoản trước khi bạn có thể quản lý nhà trọ.',
    ManagerAccessDenial.suspended =>
      'Quyền quản lý của bạn đang bị thu hồi. Vui lòng liên hệ chủ nhà.',
    ManagerAccessDenial.revoked =>
      'Lời mời kích hoạt này đã bị chủ nhà thu hồi. Hãy liên hệ chủ nhà để nhận lời mời mới.',
  };
}
