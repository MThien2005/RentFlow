import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/mock_auth_data_source.dart';

class MockAuthRepository implements AuthRepository {
  MockAuthRepository({MockAuthDataSource? dataSource})
    : _dataSource = dataSource ?? MockAuthDataSource();

  final MockAuthDataSource _dataSource;
  AuthUser? _currentUser;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Future<AuthUser> signIn({
    required String username,
    required String password,
    required UserRole role,
  }) async {
    _currentUser = await _dataSource.signIn(
      username: username,
      password: password,
      role: role,
    );
    return _currentUser!;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
  }
}
