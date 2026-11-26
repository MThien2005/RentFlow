enum UserRole { owner, manager, tenant }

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
  });

  final String id;
  final String username;
  final String displayName;
  final UserRole role;
}
