import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/repositories/auth_repository.dart';

class _User extends Fake implements User {
  _User([this.uid = 'firebase-uid']);
  @override
  String? get email => 'owner@example.invalid';
  @override
  bool get emailVerified => true;
  @override
  final String uid;
}

class _Auth extends Fake implements FirebaseAuthDataSource {
  @override
  User? currentUser = _User();
  @override
  Future<UserCredential> signIn(String email, String password) async =>
      _Credential(currentUser);
  @override
  Future<UserCredential> createAccount(String email, String password) async =>
      _Credential(currentUser);
  @override
  Future<void> reloadUser() async {}
  @override
  Future<void> refreshUser() async {}
  @override
  Future<void> signOut() async => currentUser = null;
}

class _Credential extends Fake implements UserCredential {
  _Credential(this.user);

  @override
  final User? user;
}

class _Profiles extends Fake implements FirestoreAuthDataSource {
  Map<String, dynamic> profile = {
    'userDocumentId': 'profile',
    'user_id': 'id',
    'firebase_uid': 'firebase-uid',
    'email': 'owner@example.invalid',
    'full_name': 'Owner',
    'role': 'OWNER',
    'account_status': 'ACTIVE',
  };
  FirebaseException? failure;
  void Function()? onLoad;
  @override
  Future<Map<String, dynamic>?> loadProfile(String uid) async {
    if (failure case final error?) throw error;
    onLoad?.call();
    return profile;
  }
}

void main() {
  test('uses provisioned owner role rather than selected role', () async {
    final repository = FirebaseAuthRepository(_Auth(), _Profiles());
    final user = await repository.signIn(
      username: 'owner@example.invalid',
      password: 'password',
      role: UserRole.tenant,
    );
    expect(user.role, UserRole.owner);
    await repository.signOut();
    expect(repository.currentUser, isNull);
  });

  test(
    'tenant accounts have business access before a rental link and manager role loads',
    () async {
      final functions = _Profiles();
      final repository = FirebaseAuthRepository(_Auth(), functions);
      functions.profile = {
        'userDocumentId': 'profile',
        'full_name': 'User',
        'email': 'owner@example.invalid',
        'role': 'TENANT',
        'account_status': 'ACTIVE',
      };
      final tenant = await repository.loadProfile();
      expect(tenant.access, AuthAccess.business);
      functions.profile = {
        'userDocumentId': 'profile',
        'full_name': 'User',
        'email': 'owner@example.invalid',
        'role': 'MANAGER',
        'account_status': 'ACTIVE',
      };
      final manager = await repository.loadProfile();
      expect(manager.role, UserRole.manager);
      expect(manager.access, AuthAccess.business);

      functions.profile = {
        'userDocumentId': 'profile',
        'full_name': 'User',
        'email': 'owner@example.invalid',
        'role': 'UNKNOWN',
        'account_status': 'ACTIVE',
      };
      await expectLater(repository.loadProfile(), throwsA(isA<AuthFailure>()));
      expect(repository.currentUser, isNull);
    },
  );

  test('missing, disabled and unavailable profiles fail closed', () async {
    final functions = _Profiles();
    final repository = FirebaseAuthRepository(_Auth(), functions);
    for (final code in [
      'not-found',
      'permission-denied',
      'unavailable',
      'unauthenticated',
    ]) {
      functions.failure = FirebaseException(
        plugin: 'cloud_firestore',
        code: code,
        message: code,
      );
      await expectLater(repository.loadProfile(), throwsA(isA<AuthFailure>()));
      expect(repository.currentUser, isNull);
    }
  });

  test('verification rejects a different signed-in Firebase user', () async {
    final auth = _Auth();
    final repository = FirebaseAuthRepository(auth, _Profiles());
    await repository.createAccount('owner@example.invalid', 'password');
    expect(await repository.isRegistrationEmailVerified(), isTrue);
    auth.currentUser = _User('different-user');
    await expectLater(
      repository.isRegistrationEmailVerified(),
      throwsA(isA<AuthFailure>()),
    );
    await expectLater(
      repository.completeRegistration(
        role: UserRole.tenant,
        fullName: 'Owner',
        phoneNumber: '0900000000',
      ),
      throwsA(isA<AuthFailure>()),
    );
  });

  test(
    'owner retry preserves role and rejects different registration data',
    () async {
      final profiles = _Profiles()..profile['phone_number'] = '';
      final repository = FirebaseAuthRepository(_Auth(), profiles);
      final owner = await repository.completeRegistration(
        role: UserRole.owner,
        fullName: 'Owner',
        phoneNumber: '',
      );
      expect(owner.role, UserRole.owner);
      await expectLater(
        repository.completeRegistration(
          role: UserRole.tenant,
          fullName: 'Owner',
          phoneNumber: '0900000000',
        ),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        repository.completeRegistration(
          role: UserRole.owner,
          fullName: 'Another Owner',
          phoneNumber: '',
        ),
        throwsA(isA<AuthFailure>()),
      );
    },
  );

  test(
    'registration cannot complete using a different signed-in user',
    () async {
      final auth = _Auth();
      final profiles = _Profiles()
        ..profile = {
          'userDocumentId': 'firebase-uid',
          'firebase_uid': 'firebase-uid',
          'email': 'owner@example.invalid',
          'full_name': 'Tenant',
          'phone_number': '0900000000',
          'role': 'TENANT',
          'account_status': 'ACTIVE',
        }
        ..onLoad = () => auth.currentUser = _User('other-user');
      final repository = FirebaseAuthRepository(auth, profiles);
      await repository.createAccount('owner@example.invalid', 'password');
      await expectLater(
        repository.completeRegistration(
          role: UserRole.tenant,
          fullName: 'Tenant',
          phoneNumber: '0900000000',
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(repository.currentUser, isNull);
    },
  );
}
