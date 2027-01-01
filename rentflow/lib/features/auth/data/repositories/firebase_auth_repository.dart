import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/firestore_auth_data_source.dart';
import '../datasources/firebase_auth_data_source.dart';

class FirebaseAuthRepository extends AuthRepository {
  FirebaseAuthRepository(this._auth, this._profiles);

  final FirebaseAuthDataSource _auth;
  final FirestoreAuthDataSource _profiles;
  AuthUser? _currentUser;
  String? _verifiedUid;
  String? _registrationUid;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<bool> get sessionChanges => _auth.authStateChanges.map(
    (user) =>
        user != null && (_verifiedUid == null || user.uid == _verifiedUid),
  );

  @override
  Future<AuthUser?> restoreSession() async {
    if (_auth.currentUser == null) {
      _currentUser = null;
      _verifiedUid = null;
      return null;
    }
    return loadProfile();
  }

  @override
  Future<void> createAccount(String email, String password) async {
    _currentUser = null;
    _verifiedUid = null;
    _registrationUid = null;
    try {
      final credential = await _auth.createAccount(email.trim(), password);
      final uid = credential.user?.uid;
      if (uid == null || uid != _auth.currentUser?.uid) {
        throw const AuthFailure('Phiên đăng ký không hợp lệ.');
      }
      _registrationUid = uid;
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    }
  }

  @override
  Future<bool> isRegistrationEmailVerified() async {
    try {
      final uid = _registrationUid;
      if (uid == null || _auth.currentUser?.uid != uid) {
        throw const AuthFailure(
          'Phiên đăng ký đã thay đổi. Vui lòng đăng nhập lại.',
        );
      }
      await _auth.reloadUser();
      if (_auth.currentUser?.uid != uid || _registrationUid != uid) {
        throw const AuthFailure(
          'Phiên đăng ký đã thay đổi. Vui lòng đăng nhập lại.',
        );
      }
      return _auth.currentUser!.emailVerified;
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    }
  }

  @override
  Future<void> sendVerification() async {
    try {
      await _auth.sendVerification();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordReset(email.trim());
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      throw AuthFailure(_authMessage(error.code));
    }
  }

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    if (currentPassword.isEmpty || newPassword.length < 8) {
      throw const AuthFailure(
        'Mật khẩu hiện tại là bắt buộc và mật khẩu mới phải có ít nhất 8 ký tự.',
      );
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null || _verifiedUid != uid || _currentUser?.role != UserRole.manager) {
      throw const AuthFailure('Chỉ Manager đang đăng nhập mới được đổi mật khẩu.');
    }
    try {
      await _auth.changePassword(currentPassword, newPassword);
      if (_auth.currentUser?.uid != uid) {
        throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
      }
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(switch (error.code) {
        'wrong-password' || 'invalid-credential' => 'Mật khẩu hiện tại không đúng.',
        'weak-password' => 'Mật khẩu mới chưa đủ mạnh.',
        _ => _authMessage(error.code),
      });
    }
  }

  @override
  Future<AuthUser> completeRegistration({
    required UserRole role,
    required String fullName,
    required String phoneNumber,
  }) async {
    if (role != UserRole.tenant && role != UserRole.owner) {
      throw const AuthFailure('Loại đăng ký không được hỗ trợ.');
    }
    final registrationUid = _registrationUid;
    try {
      await _auth.refreshUser();
      if (registrationUid != null &&
          (_registrationUid != registrationUid ||
              _auth.currentUser?.uid != registrationUid)) {
        throw const AuthFailure(
          'Phiên đăng ký đã thay đổi. Vui lòng đăng nhập lại.',
        );
      }
      if (_auth.currentUser?.emailVerified != true) {
        throw const AuthFailure(
          'Vui lòng xác minh email trước khi tiếp tục.',
          reason: AuthFailureReason.verificationRequired,
        );
      }
      final firebaseUser = _auth.currentUser!;
      final email = firebaseUser.email;
      if (email == null || email.isEmpty || email.contains('/')) {
        throw const AuthFailure('Email không hợp lệ để tạo hồ sơ.');
      }
      final name = fullName.trim();
      final phone = role == UserRole.owner ? '' : phoneNumber.trim();
      final existing = await _profiles.loadProfile(firebaseUser.uid);
      if (existing != null) {
        _checkRetry(existing, firebaseUser.uid, email, name, phone, role);
        return await loadProfile(expectedUid: firebaseUser.uid);
      }
      try {
        await _profiles.createRegistration(
          role: role,
          uid: firebaseUser.uid,
          email: email,
          fullName: name,
          phoneNumber: phone,
        );
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied' &&
            error.code != 'already-exists') {
          rethrow;
        }
        final retry = await _profiles.loadProfile(firebaseUser.uid);
        if (retry == null) rethrow;
        _checkRetry(retry, firebaseUser.uid, email, name, phone, role);
      }
      return await loadProfile(expectedUid: firebaseUser.uid);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    } on FirebaseException catch (error) {
      throw _firestoreFailure(error);
    } on FormatException {
      throw const AuthFailure(
        'Hồ sơ không nhất quán. Vui lòng liên hệ quản trị viên.',
      );
    }
  }

  static void _checkRetry(
    Map<String, dynamic> profile,
    String uid,
    String email,
    String name,
    String phone,
    UserRole role,
  ) {
    if (profile['firebase_uid'] != uid ||
        profile['role'] != (role == UserRole.owner ? 'OWNER' : 'TENANT') ||
        profile['account_status'] != 'ACTIVE' ||
        profile['email'] != email ||
        profile['full_name'] != name ||
        profile['phone_number'] != phone) {
      throw const AuthFailure(
        'Hồ sơ không nhất quán hoặc thông tin không khớp. Vui lòng liên hệ quản trị viên.',
      );
    }
  }

  @override
  Future<AuthUser> signIn({
    required String username,
    required String password,
    required UserRole role,
  }) async {
    _currentUser = null;
    _verifiedUid = null;
    _registrationUid = null;
    try {
      await _auth.signIn(username.trim(), password);
      return await loadProfile();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    }
  }

  Future<AuthUser> loadProfile({String? expectedUid}) async {
    _currentUser = null;
    try {
      await _auth.refreshUser();
      final firebaseUser = _auth.currentUser;
      if (firebaseUser == null ||
          (expectedUid != null && firebaseUser.uid != expectedUid)) {
        throw const AuthFailure(
          'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
        );
      }
      if (!firebaseUser.emailVerified) {
        throw const AuthFailure(
          'Vui lòng xác minh email trước khi tiếp tục.',
          reason: AuthFailureReason.verificationRequired,
        );
      }
      final profile = await _profiles.loadProfile(firebaseUser.uid);
      if (profile == null) {
        throw const AuthFailure(
          'Chưa có hồ sơ. Vui lòng hoàn tất đăng ký hoặc liên hệ quản trị viên.',
          reason: AuthFailureReason.profileMissing,
        );
      }
      if (_auth.currentUser?.uid != firebaseUser.uid) {
        throw const AuthFailure(
          'Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.',
        );
      }
      final id = profile['userDocumentId'];
      final name = profile['full_name'];
      if (id is! String ||
          id.isEmpty ||
          name is! String ||
          name.isEmpty ||
          profile['email'] != firebaseUser.email) {
        throw const AuthFailure(
          'Hồ sơ không hợp lệ. Vui lòng liên hệ quản trị viên.',
        );
      }
      if (profile['account_status'] != 'ACTIVE') {
        throw const AuthFailure(
          'Tài khoản không được phép truy cập.',
          reason: AuthFailureReason.denied,
        );
      }
      final (role, access) = switch (profile['role']) {
        'OWNER' => (UserRole.owner, AuthAccess.business),
        'TENANT' => (UserRole.tenant, AuthAccess.business),
        'MANAGER' => (UserRole.manager, AuthAccess.business),
        _ => throw const AuthFailure(
          'Tài khoản chưa được phép truy cập. Vui lòng liên hệ quản trị viên.',
        ),
      };
      final user = AuthUser(
        id: id,
        username: firebaseUser.email ?? '',
        displayName: name,
        role: role,
        access: access,
        authUid: firebaseUser.uid,
      );
      _currentUser = user;
      _verifiedUid = firebaseUser.uid;
      return user;
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    } on FirebaseException catch (error) {
      throw _firestoreFailure(error);
    } on FormatException {
      throw const AuthFailure(
        'Hồ sơ không hợp lệ. Vui lòng liên hệ quản trị viên.',
      );
    }
  }

  static AuthFailure _firestoreFailure(FirebaseException error) => AuthFailure(
    switch (error.code) {
      'permission-denied' || 'already-exists' =>
        'Không thể tạo hoặc đọc hồ sơ. Vui lòng liên hệ quản trị viên.',
      'unauthenticated' => 'Phiên đăng nhập hết hạn. Vui lòng đăng nhập lại.',
      'unavailable' ||
      'deadline-exceeded' => 'Không thể kết nối máy chủ. Vui lòng thử lại.',
      _ => 'Không thể truy cập hồ sơ. Vui lòng thử lại.',
    },
    reason: switch (error.code) {
      'permission-denied' => AuthFailureReason.denied,
      _ => AuthFailureReason.generic,
    },
  );

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _verifiedUid = null;
    _registrationUid = null;
    try {
      await _auth.signOut();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_authMessage(error.code));
    }
  }

  static String _authMessage(String code) => switch (code) {
    'invalid-email' => 'Email không hợp lệ.',
    'email-already-in-use' => 'Email đã được sử dụng.',
    'weak-password' => 'Mật khẩu không đủ mạnh.',
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'Email hoặc mật khẩu không đúng.',
    'user-disabled' => 'Tài khoản đã bị vô hiệu hóa.',
    'network-request-failed' => 'Không thể kết nối mạng. Vui lòng thử lại.',
    'user-token-expired' ||
    'no-current-user' => 'Phiên đăng nhập hết hạn. Vui lòng đăng nhập lại.',
    _ => 'Không thể xác thực lúc này. Vui lòng thử lại.',
  };
}
