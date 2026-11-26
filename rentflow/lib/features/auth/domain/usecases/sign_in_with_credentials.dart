import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

class SignInWithCredentials {
  const SignInWithCredentials(this._repository);

  final AuthRepository _repository;

  Future<AuthUser> call({
    required String username,
    required String password,
    required UserRole role,
  }) {
    return _repository.signIn(
      username: username,
      password: password,
      role: role,
    );
  }
}
