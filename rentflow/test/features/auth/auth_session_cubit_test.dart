import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/repositories/auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_state.dart';

class _Repository extends AuthRepository {
  final changes = StreamController<bool>.broadcast();
  AuthFailure? failure;
  bool created = false;
  bool verificationSent = false;
  bool failSignOut = false;
  bool failVerificationUnexpectedly = false;
  String? changedPassword;
  bool verified = false;
  int completionCount = 0;
  Completer<bool>? verificationCheck;
  AuthUser? user;

  @override
  AuthUser? get currentUser => user;
  @override
  Stream<bool> get sessionChanges => changes.stream;
  @override
  Future<AuthUser?> restoreSession() async => user;
  @override
  Future<void> createAccount(String email, String password) async {
    created = true;
  }

  @override
  Future<void> sendVerification() async {
    if (failVerificationUnexpectedly) throw StateError('Test failure');
    verificationSent = true;
  }

  @override
  Future<bool> isRegistrationEmailVerified() async =>
      verificationCheck == null ? verified : verificationCheck!.future;

  @override
  Future<AuthUser> completeRegistration({
    required UserRole role,
    required String fullName,
    required String phoneNumber,
  }) async {
    completionCount++;
    if (failure case final error?) throw error;
    return user = AuthUser(
      id: 'user',
      username: 'test@example.invalid',
      displayName: fullName,
      role: role,
    );
  }

  @override
  Future<AuthUser> signIn({
    required String username,
    required String password,
    required UserRole role,
  }) async => throw const AuthFailure('test');
  @override
  Future<void> signOut() async {
    if (failSignOut) throw const AuthFailure('Sign out failed');
    user = null;
  }

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    changedPassword = '$currentPassword:$newPassword';
  }
}

void main() {
  test(
    'manager can request a password change through the auth session',
    () async {
      final repository = _Repository()
        ..user = const AuthUser(
          id: 'manager-1',
          username: 'manager@example.invalid',
          displayName: 'Manager',
          role: UserRole.manager,
        );
      final cubit = AuthCubit(
        signIn: SignInWithCredentials(repository),
        signOut: SignOut(repository),
        session: ManageAuthSession(repository),
      );
      await cubit.start();

      await cubit.changePassword('old-password', 'new-password-123');

      expect(repository.changedPassword, 'old-password:new-password-123');
      await cubit.close();
      await repository.changes.close();
    },
  );

  test('non-manager cannot request a manager password change', () async {
    final repository = _Repository()
      ..user = const AuthUser(
        id: 'tenant-1',
        username: 'tenant@example.invalid',
        displayName: 'Tenant',
        role: UserRole.tenant,
      );
    final cubit = AuthCubit(
      signIn: SignInWithCredentials(repository),
      signOut: SignOut(repository),
      session: ManageAuthSession(repository),
    );
    await cubit.start();

    await expectLater(
      cubit.changePassword('old-password', 'new-password-123'),
      throwsA(isA<AuthFailure>()),
    );

    expect(repository.changedPassword, isNull);
    await cubit.close();
    await repository.changes.close();
  });

  test('owner registration completes only after verification', () async {
    final repository = _Repository();
    final cubit = AuthCubit(
      signIn: SignInWithCredentials(repository),
      signOut: SignOut(repository),
      session: ManageAuthSession(repository),
    );
    await cubit.register(
      'owner@example.invalid',
      'test-password',
      const RegistrationDraft(
        role: UserRole.owner,
        fullName: 'Owner',
        phoneNumber: '',
      ),
    );
    expect(repository.created && repository.verificationSent, isTrue);
    await cubit.retryRegistration();
    expect(repository.completionCount, 0);
    repository.verified = true;
    await cubit.retryRegistration();
    expect(cubit.currentUser?.role, UserRole.owner);
    await cubit.close();
    await repository.changes.close();
  });

  test(
    'registration failure retains draft and requires explicit retry',
    () async {
      final repository = _Repository();
      final cubit = AuthCubit(
        signIn: SignInWithCredentials(repository),
        signOut: SignOut(repository),
        session: ManageAuthSession(repository),
      );

      const draft = RegistrationDraft(
        role: UserRole.tenant,
        fullName: 'Owner',
        phoneNumber: '0900000000',
      );
      await cubit.start();
      await cubit.register('test@example.invalid', 'test-password', draft);
      expect(repository.created && repository.verificationSent, isTrue);
      expect(cubit.state, isA<AuthRegistrationPending>());
      repository.failure = const AuthFailure('Server offline');
      await cubit.completeRegistration(draft);
      expect((cubit.state as AuthRegistrationPending).draft, draft);
      expect(cubit.currentUser, isNull);
      repository.failure = null;
      await cubit.completeRegistration(draft);
      expect(cubit.currentUser?.role, UserRole.tenant);
      repository.changes.add(false);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.currentUser, isNull);
      await cubit.close();
      await repository.changes.close();
    },
  );

  test(
    'verification completes registration using the original draft',
    () async {
      final repository = _Repository();
      final cubit = AuthCubit(
        signIn: SignInWithCredentials(repository),
        signOut: SignOut(repository),
        session: ManageAuthSession(repository),
      );
      const draft = RegistrationDraft(
        role: UserRole.tenant,
        fullName: 'Owner',
        phoneNumber: '0900000000',
      );
      await cubit.register('test@example.invalid', 'test-password', draft);
      await cubit.retryRegistration();
      expect(repository.completionCount, 0);
      expect(cubit.state, isA<AuthRegistrationPending>());
      repository.verified = true;
      repository.failure = const AuthFailure('Server offline');
      await cubit.retryRegistration();
      expect((cubit.state as AuthRegistrationPending).canRetry, isTrue);
      expect(cubit.currentUser, isNull);
      repository.failure = null;
      await cubit.retryRegistration();
      expect(cubit.currentUser?.displayName, 'Owner');
      expect(repository.completionCount, 2);
      await cubit.close();
      await repository.changes.close();
    },
  );

  test('sign out invalidates an in-flight verification check', () async {
    final repository = _Repository()..verificationCheck = Completer<bool>();
    final cubit = AuthCubit(
      signIn: SignInWithCredentials(repository),
      signOut: SignOut(repository),
      session: ManageAuthSession(repository),
    );
    const draft = RegistrationDraft(
      role: UserRole.tenant,
      fullName: 'Owner',
      phoneNumber: '0900000000',
    );
    await cubit.register('test@example.invalid', 'test-password', draft);
    final check = cubit.retryRegistration();
    await cubit.signOut();
    repository.verificationCheck!.complete(true);
    await check;
    expect(repository.completionCount, 0);
    expect(cubit.state, isA<AuthUnauthenticated>());
    await cubit.close();
    await repository.changes.close();
  });

  test(
    'failed sign out revokes application access and reports failure',
    () async {
      final repository = _Repository()
        ..user = const AuthUser(
          id: 'user',
          username: 'test@example.invalid',
          displayName: 'Owner',
          role: UserRole.tenant,
        )
        ..failSignOut = true;
      final cubit = AuthCubit(
        signIn: SignInWithCredentials(repository),
        signOut: SignOut(repository),
        session: ManageAuthSession(repository),
      );
      await cubit.start();
      expect(cubit.currentUser, isNotNull);
      await cubit.signOut();
      expect(cubit.currentUser, isNull);
      expect((cubit.state as AuthUnauthenticated).errorMessage, isNotNull);
      await cubit.close();
      await repository.changes.close();
    },
  );

  test(
    'unexpected verification failure keeps registration recoverable',
    () async {
      final repository = _Repository()..failVerificationUnexpectedly = true;
      final cubit = AuthCubit(
        signIn: SignInWithCredentials(repository),
        signOut: SignOut(repository),
        session: ManageAuthSession(repository),
      );
      const draft = RegistrationDraft(
        role: UserRole.tenant,
        fullName: 'Owner',
        phoneNumber: '0900000000',
      );
      await cubit.register('test@example.invalid', 'test-password', draft);
      final state = cubit.state as AuthRegistrationPending;
      expect(state.draft, draft);
      expect(state.message, isNotNull);
      expect(cubit.currentUser, isNull);
      await cubit.close();
      await repository.changes.close();
    },
  );
}
