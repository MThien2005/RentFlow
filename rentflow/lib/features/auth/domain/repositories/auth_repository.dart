import '../entities/auth_user.dart';

abstract class AuthRepository {
  AuthUser? get currentUser;

  Future<AuthUser> signIn({
    required String username,
    required String password,
    required UserRole role,
  });

  Future<void> signOut();

  Stream<bool> get sessionChanges => const Stream.empty();

  Future<AuthUser?> restoreSession() async => currentUser;

  Future<void> createAccount(String email, String password) =>
      throw const AuthFailure('Chức năng đăng ký chưa khả dụng.');

  Future<void> sendVerification() =>
      throw const AuthFailure('Chức năng xác minh email chưa khả dụng.');

  Future<bool> isRegistrationEmailVerified() =>
      throw const AuthFailure('Không thể kiểm tra email xác minh.');

  Future<AuthUser> completeRegistration({
    required UserRole role,
    required String fullName,
    required String phoneNumber,
  }) => throw const AuthFailure('Chức năng đăng ký chưa khả dụng.');

  Future<void> sendPasswordReset(String email) =>
      throw const AuthFailure('Chức năng khôi phục mật khẩu chưa khả dụng.');

  Future<void> changePassword(String currentPassword, String newPassword) =>
      throw const AuthFailure('Chức năng đổi mật khẩu chưa khả dụng.');
}

enum AuthFailureReason { generic, verificationRequired, profileMissing, denied }

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.reason = AuthFailureReason.generic});

  final String message;
  final AuthFailureReason reason;

  @override
  String toString() => message;
}
