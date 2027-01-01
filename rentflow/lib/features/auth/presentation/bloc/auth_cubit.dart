import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/sign_in_with_credentials.dart';
import '../../domain/usecases/sign_out.dart';
import '../../domain/usecases/manage_auth_session.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required SignInWithCredentials signIn,
    required SignOut signOut,
    ManageAuthSession? session,
  }) : _signIn = signIn,
       _signOut = signOut,
       _session = session,
       super(const AuthUnauthenticated());

  final SignInWithCredentials _signIn;
  final SignOut _signOut;
  final ManageAuthSession? _session;
  StreamSubscription<bool>? _subscription;
  Timer? _verificationTimer;
  int _registrationGeneration = 0;
  bool _checkingVerification = false;
  bool get supportsSession => _session != null;

  AuthUser? get currentUser => switch (state) {
    AuthAuthenticated(:final user) => user,
    _ => null,
  };

  Future<void> signIn(String username, String password, UserRole role) async {
    _stopVerification();
    emit(const AuthLoading());
    try {
      final user = await _signIn(
        username: username,
        password: password,
        role: role,
      );
      _emitUser(user);
    } on AuthFailure catch (failure) {
      _emitFailure(failure);
    } catch (_, stack) {
      addError(StateError('Unexpected sign-in failure'), stack);
      emit(
        const AuthUnauthenticated(
          errorMessage: 'Không thể đăng nhập lúc này. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> start() async {
    final session = _session;
    if (session == null) return;
    _subscription = session.changes.listen(
      (signedIn) {
        if (!signedIn &&
            (state is AuthAuthenticated ||
                state is AuthTenantPending ||
                state is AuthRegistrationPending)) {
          _stopVerification();
          emit(const AuthUnauthenticated());
        }
      },
      onError: (Object error, StackTrace stack) {
        addError(StateError('Authentication session stream failed'), stack);
        emit(
          const AuthUnauthenticated(
            errorMessage: 'Không thể theo dõi phiên đăng nhập.',
          ),
        );
      },
    );
    emit(const AuthLoading());
    try {
      final user = await session.restore();
      if (user == null) {
        emit(const AuthUnauthenticated());
      } else {
        _emitUser(user);
      }
    } on AuthFailure catch (failure) {
      _emitFailure(failure);
    } catch (_, stack) {
      addError(StateError('Unexpected session restoration failure'), stack);
      emit(
        const AuthUnauthenticated(
          errorMessage: 'Không thể khôi phục phiên. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> register(
    String email,
    String password,
    RegistrationDraft draft,
  ) async {
    final session = _session;
    if (session == null) return;
    _stopVerification();
    if (draft.role != UserRole.tenant && draft.role != UserRole.owner) {
      emit(
        const AuthUnauthenticated(
          errorMessage: 'Loại đăng ký không được hỗ trợ.',
        ),
      );
      return;
    }
    emit(const AuthLoading());
    try {
      await session.createAccount(email, password);
    } on AuthFailure catch (failure) {
      _emitFailure(failure);
      return;
    } catch (_, stack) {
      addError(StateError('Unexpected account creation failure'), stack);
      emit(
        const AuthUnauthenticated(
          errorMessage: 'Không thể tạo tài khoản. Vui lòng thử lại.',
        ),
      );
      return;
    }
    try {
      await session.sendVerification();
      emit(AuthRegistrationPending(draft: draft, automatic: true));
      _watchVerification(draft);
    } on AuthFailure catch (failure) {
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: failure.message,
          automatic: true,
        ),
      );
      _watchVerification(draft);
    } catch (_, stack) {
      addError(StateError('Unexpected verification email failure'), stack);
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: 'Không thể gửi email xác minh. Vui lòng thử lại.',
          automatic: true,
        ),
      );
      _watchVerification(draft);
    }
  }

  void _stopVerification() {
    _verificationTimer?.cancel();
    _verificationTimer = null;
    _registrationGeneration++;
  }

  void _watchVerification(RegistrationDraft draft) {
    _verificationTimer?.cancel();
    _verificationTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkVerification(draft),
    );
  }

  Future<void> retryRegistration() async {
    final pending = state;
    if (pending is! AuthRegistrationPending || pending.draft == null) return;
    _watchVerification(pending.draft!);
    await _checkVerification(pending.draft!);
  }

  Future<void> _checkVerification(RegistrationDraft draft) async {
    final session = _session;
    final pending = state;
    if (session == null ||
        _checkingVerification ||
        pending is! AuthRegistrationPending ||
        pending.draft != draft) {
      return;
    }
    _checkingVerification = true;
    final generation = _registrationGeneration;
    try {
      final verified = await session.isRegistrationEmailVerified();
      if (isClosed || generation != _registrationGeneration) return;
      if (verified) {
        await completeRegistration(draft);
      } else if (pending.canRetry) {
        emit(AuthRegistrationPending(draft: draft, automatic: true));
      }
    } on AuthFailure catch (failure) {
      if (isClosed || generation != _registrationGeneration) return;
      _verificationTimer?.cancel();
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: failure.message,
          canRetry: true,
          automatic: true,
        ),
      );
    } catch (_, stack) {
      if (isClosed || generation != _registrationGeneration) return;
      _verificationTimer?.cancel();
      addError(StateError('Unexpected verification check failure'), stack);
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: 'Không thể kiểm tra email. Vui lòng thử lại.',
          canRetry: true,
          automatic: true,
        ),
      );
    } finally {
      _checkingVerification = false;
    }
  }

  Future<void> resendVerification() async {
    final session = _session;
    final previous = state;
    if (session == null || previous is! AuthRegistrationPending) return;
    emit(const AuthLoading());
    try {
      await session.sendVerification();
      emit(
        AuthRegistrationPending(
          draft: previous.draft,
          message: 'Đã gửi email xác minh. Vui lòng kiểm tra hộp thư.',
          automatic: previous.automatic,
          needsVerification: previous.needsVerification,
          canRetry: previous.canRetry,
        ),
      );
    } on AuthFailure catch (failure) {
      emit(
        AuthRegistrationPending(
          draft: previous.draft,
          message: failure.message,
          automatic: previous.automatic,
          needsVerification: previous.needsVerification,
          canRetry: previous.canRetry,
        ),
      );
    } catch (_, stack) {
      addError(StateError('Unexpected verification email failure'), stack);
      emit(
        AuthRegistrationPending(
          draft: previous.draft,
          message: 'Không thể gửi email xác minh. Vui lòng thử lại.',
          automatic: previous.automatic,
          needsVerification: previous.needsVerification,
          canRetry: previous.canRetry,
        ),
      );
    }
  }

  Future<void> completeRegistration(RegistrationDraft draft) async {
    final session = _session;
    if (session == null) return;
    final previous = state;
    final automatic = previous is AuthRegistrationPending && previous.automatic;
    _stopVerification();
    final generation = _registrationGeneration;
    emit(const AuthLoading());
    try {
      final user = await session.completeRegistration(
        role: draft.role,
        fullName: draft.fullName,
        phoneNumber: draft.phoneNumber,
      );
      if (isClosed || generation != _registrationGeneration) return;
      _emitUser(user);
    } on AuthFailure catch (failure) {
      if (isClosed || generation != _registrationGeneration) return;
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: failure.message,
          needsVerification:
              failure.reason == AuthFailureReason.verificationRequired,
          canRetry: true,
          automatic: automatic,
        ),
      );
      if (automatic &&
          failure.reason == AuthFailureReason.verificationRequired) {
        _watchVerification(draft);
      }
    } catch (_, stack) {
      if (isClosed || generation != _registrationGeneration) return;
      addError(StateError('Unexpected registration completion failure'), stack);
      emit(
        AuthRegistrationPending(
          draft: draft,
          message: 'Không thể hoàn tất đăng ký. Vui lòng thử lại.',
          canRetry: true,
          automatic: automatic,
        ),
      );
    }
  }

  Future<String> resetPassword(String email) async {
    final session = _session;
    if (session == null) return 'Chức năng khôi phục mật khẩu chưa khả dụng.';
    try {
      await session.resetPassword(email);
      return 'Nếu email hợp lệ, hướng dẫn đặt lại mật khẩu đã được gửi.';
    } on AuthFailure catch (failure) {
      return failure.message;
    } catch (_, stack) {
      addError(StateError('Unexpected password reset failure'), stack);
      return 'Không thể gửi yêu cầu đặt lại mật khẩu. Vui lòng thử lại.';
    }
  }

  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final session = _session;
    final user = currentUser;
    if (session == null || user?.role != UserRole.manager) {
      throw const AuthFailure(
        'Không thể đổi mật khẩu trong phiên hiện tại.',
        reason: AuthFailureReason.denied,
      );
    }
    await session.changePassword(currentPassword, newPassword);
  }

  void _emitFailure(AuthFailure failure) {
    if (failure.reason == AuthFailureReason.verificationRequired ||
        failure.reason == AuthFailureReason.profileMissing) {
      emit(
        AuthRegistrationPending(
          message: failure.message,
          needsVerification:
              failure.reason == AuthFailureReason.verificationRequired,
        ),
      );
    } else {
      emit(AuthUnauthenticated(errorMessage: failure.message));
    }
  }

  void _emitUser(AuthUser user) {
    if (user.role == UserRole.tenant &&
        user.access == AuthAccess.tenantLinkPending) {
      emit(AuthTenantPending(user));
    } else {
      emit(AuthAuthenticated(user));
    }
  }

  Future<void> signOut() async {
    _stopVerification();
    try {
      await _signOut();
      emit(const AuthUnauthenticated());
    } on AuthFailure {
      emit(
        const AuthUnauthenticated(
          errorMessage:
              'Không thể đăng xuất khỏi Firebase. Phiên có thể vẫn còn.',
        ),
      );
    } catch (_, stack) {
      addError(StateError('Unexpected sign-out failure'), stack);
      emit(
        const AuthUnauthenticated(
          errorMessage:
              'Không thể đăng xuất khỏi Firebase. Phiên có thể vẫn còn.',
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    _stopVerification();
    await _subscription?.cancel();
    return super.close();
  }
}
