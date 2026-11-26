import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/sign_in_with_credentials.dart';
import '../../domain/usecases/sign_out.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({required SignInWithCredentials signIn, required SignOut signOut})
    : _signIn = signIn,
      _signOut = signOut,
      super(const AuthUnauthenticated());

  final SignInWithCredentials _signIn;
  final SignOut _signOut;

  AuthUser? get currentUser => switch (state) {
    AuthAuthenticated(:final user) => user,
    _ => null,
  };

  Future<void> signIn(String username, String password, UserRole role) async {
    emit(const AuthLoading());
    try {
      final user = await _signIn(
        username: username,
        password: password,
        role: role,
      );
      emit(AuthAuthenticated(user));
    } on AuthFailure catch (failure) {
      emit(AuthUnauthenticated(errorMessage: failure.message));
    } catch (_) {
      emit(
        const AuthUnauthenticated(
          errorMessage: 'Không thể đăng nhập lúc này. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> signOut() async {
    await _signOut();
    emit(const AuthUnauthenticated());
  }
}
