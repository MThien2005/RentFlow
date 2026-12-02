enum UserRole { owner, manager, tenant }

enum AuthAccess { business, tenantLinkPending }

extension UserRoleLabel on UserRole {
  String get label => switch (this) {
    UserRole.owner => 'Chủ sở hữu',
    UserRole.manager => 'Quản lý viên',
    UserRole.tenant => 'Người thuê',
  };
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    this.access = AuthAccess.business,
  });

  final String id;
  final String username;
  final String displayName;
  final UserRole role;
  final AuthAccess access;
}
