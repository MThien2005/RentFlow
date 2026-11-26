import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';

class MockAuthDataSource {
  static const demoUsername = 'admin123';
  static const demoPassword = 'admin123';
  static const managerUsername = 'manager123';
  static const managerPassword = 'manager123';
  static const tenantUsername = 'tenant123';
  static const tenantPassword = 'tenant123';

  Future<AuthUser> signIn({
    required String username,
    required String password,
    required UserRole role,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final normalizedUsername = username.trim().toLowerCase();
    if (role == UserRole.owner &&
        normalizedUsername == demoUsername &&
        password == demoPassword) {
      return const AuthUser(
        id: 'demo-owner',
        username: demoUsername,
        displayName: 'Chủ sở hữu',
        role: UserRole.owner,
      );
    }
    if (role == UserRole.owner &&
        normalizedUsername == managerUsername &&
        password == managerPassword) {
      return const AuthUser(
        id: 'manager-1',
        username: managerUsername,
        displayName: 'Trần Văn Nam',
        role: UserRole.manager,
      );
    }
    if (role == UserRole.tenant &&
        normalizedUsername == tenantUsername &&
        password == tenantPassword) {
      return const AuthUser(
        id: 'demo-tenant',
        username: tenantUsername,
        displayName: 'Nguyễn Văn A',
        role: UserRole.tenant,
      );
    }
    throw const AuthFailure('Sai tài khoản hoặc mật khẩu. Vui lòng thử lại.');
  }
}
