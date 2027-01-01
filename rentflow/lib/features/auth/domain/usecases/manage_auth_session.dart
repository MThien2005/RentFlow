import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class ManageAuthSession {
  const ManageAuthSession(this.repository);

  final AuthRepository repository;

  Stream<bool> get changes => repository.sessionChanges;
  Future<AuthUser?> restore() => repository.restoreSession();
  Future<void> createAccount(String email, String password) =>
      repository.createAccount(email, password);
  Future<void> sendVerification() => repository.sendVerification();
  Future<bool> isRegistrationEmailVerified() =>
      repository.isRegistrationEmailVerified();
  Future<void> resetPassword(String email) =>
      repository.sendPasswordReset(email);
  Future<void> changePassword(String currentPassword, String newPassword) =>
      repository.changePassword(currentPassword, newPassword);
  Future<AuthUser> completeRegistration({
    required UserRole role,
    required String fullName,
    required String phoneNumber,
  }) => repository.completeRegistration(
    role: role,
    fullName: fullName,
    phoneNumber: phoneNumber,
  );
}
