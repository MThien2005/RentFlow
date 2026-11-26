import '../../../../assignment/domain/entities/manager_assignment.dart';

/// What a signed-in Manager may reach: one assigned property and the
/// permission groups the Owner granted.
class ManagerAccess {
  const ManagerAccess({required this.assignment, required this.propertyName});

  final ManagerAssignment assignment;
  final String propertyName;

  String get propertyId => assignment.propertyId;

  bool can(ManagerPermission permission) =>
      assignment.can(permission, propertyId);

  bool owns(String propertyId) => propertyId == this.propertyId;

  /// Throws when the permission is missing, regardless of what the UI shows.
  void require(ManagerPermission permission) {
    if (!can(permission)) {
      throw ManagerException(
        'Bạn chưa được cấp quyền "${permission.title}" cho nhà trọ này.',
      );
    }
  }
}

enum ManagerAccessDenial { notFound, noProperty, pending, suspended }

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
  };
}
