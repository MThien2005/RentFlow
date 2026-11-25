import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';

class MockAuthDataSource {
  static const demoUsername = 'admin123';
  static const demoPassword = 'admin123';

  Future<AuthUser> signIn({
    required String username,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (username.trim().toLowerCase() != demoUsername ||
        password != demoPassword) {
      throw const AuthFailure('Sai tài khoản hoặc mật khẩu. Vui lòng thử lại.');
    }

    return const AuthUser(
      id: 'demo-owner',
      username: demoUsername,
      displayName: 'Chủ sở hữu',
      role: UserRole.owner,
    );
  }
}
