import '../../domain/entities/auth_user.dart';

sealed class AuthState {
  const AuthState();
}

final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated({this.errorMessage});

  final String? errorMessage;
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

final class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.user);

  final AuthUser user;
}

final class AuthTenantPending extends AuthState {
  const AuthTenantPending(this.user);
  final AuthUser user;
}

class RegistrationDraft {
  const RegistrationDraft({
    required this.role,
    required this.fullName,
    required this.phoneNumber,
  });

  final UserRole role;
  final String fullName;
  final String phoneNumber;
}

final class AuthRegistrationPending extends AuthState {
  const AuthRegistrationPending({
    this.draft,
    this.message,
    this.needsVerification = true,
    this.canRetry = false,
    this.automatic = false,
  });

  final RegistrationDraft? draft;
  final String? message;
  final bool needsVerification;
  final bool canRetry;
  final bool automatic;
}
