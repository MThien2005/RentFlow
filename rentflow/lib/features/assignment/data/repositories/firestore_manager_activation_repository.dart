import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/manager_assignment.dart';
import '../../domain/repositories/manager_activation_repository.dart';

/// Client-side Manager invitation activation. The invitation, profile,
/// identity mapping, email reservation and assignment are committed as one
/// Firestore batch; Security Rules validate every linked write.
class FirestoreManagerActivationRepository
    implements ManagerActivationRepository {
  FirestoreManagerActivationRepository(this._firestore, this._auth);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<void> begin({required String email, required String password}) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedEmail)) {
      throw const ManagerException('Email không hợp lệ.');
    }
    if (password.length < 8) {
      throw const ManagerException('Mật khẩu cần có ít nhất 8 ký tự.');
    }

    User? user = _auth.currentUser;
    if (user != null && user.email?.toLowerCase() != normalizedEmail) {
      throw const ManagerException(
        'Đang có phiên đăng nhập email khác. Hãy đăng xuất trước khi kích hoạt.',
      );
    }
    try {
      if (user == null) {
        try {
          final credential = await _auth.createUserWithEmailAndPassword(
            email: normalizedEmail,
            password: password,
          );
          user = credential.user;
        } on FirebaseAuthException catch (error) {
          if (error.code != 'email-already-in-use') {
            rethrow;
          }
          final credential = await _auth.signInWithEmailAndPassword(
            email: normalizedEmail,
            password: password,
          );
          user = credential.user;
        }
      }
      if (user == null || user.email?.toLowerCase() != normalizedEmail) {
        throw const ManagerException('Không thể xác minh tài khoản.');
      }
      await user.reload();
      user = _auth.currentUser;
      if (user == null) {
        throw const ManagerException('Phiên đăng nhập đã hết hạn.');
      }
      if (!user.emailVerified) await user.sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw ManagerException(_authError(error.code));
    }
  }

  @override
  Future<void> completeActivation(String activationCode) async {
    final code = activationCode.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(code)) {
      throw const ManagerException('Mã kích hoạt không hợp lệ.');
    }
    var user = _auth.currentUser;
    if (user == null) {
      throw const ManagerException('Đăng nhập email đã được mời trước.');
    }
    try {
      await user.reload();
      user = _auth.currentUser;
      if (user == null || !user.emailVerified) {
        throw const ManagerException(
          'Hãy xác minh email trong hộp thư rồi thử kích hoạt lại.',
        );
      }
      // `reload()` refreshes the User object, but Firestore Rules evaluate the
      // `email_verified` claim from the Firebase ID token. Refresh that token
      // before the atomic activation batch so Rules see the verified email.
      await user.getIdToken(true);
      final uid = user.uid;
      final email = user.email?.trim().toLowerCase();
      if (email == null || email.isEmpty) {
        throw const ManagerException('Tài khoản không có email hợp lệ.');
      }
      final inviteRef = _firestore.collection('ManagerInvitations').doc(code);
      final inviteSnapshot = await inviteRef.get(
        const GetOptions(source: Source.server),
      );
      final invite = inviteSnapshot.data();
      if (invite == null ||
          invite['email'] != email ||
          invite['status'] != 'PENDING') {
        throw const ManagerException(
          'Lời mời không tồn tại, đã dùng, hết hạn hoặc không khớp email.',
        );
      }
      final properties = await inviteRef
          .collection('properties')
          .get(const GetOptions(source: Source.server));
      if (properties.docs.isEmpty) {
        throw const ManagerException('Lời mời chưa có nhà trọ được phân công.');
      }
      final profileRef = _firestore.collection('Users').doc(uid);
      final mappingRef = _firestore.collection('AuthUidMappings').doc(uid);
      final reservationRef = _firestore
          .collection('AuthEmailReservations')
          .doc(email);
      final assignmentRef = _firestore
          .collection('ManagerAssignments')
          .doc(uid);
      final batch = _firestore.batch();
      final now = FieldValue.serverTimestamp();
      batch.set(profileRef, {
        'user_id': uid,
        'firebase_uid': uid,
        'full_name': invite['full_name'],
        'email': email,
        'phone_number': invite['phone_number'] ?? '',
        'role': 'MANAGER',
        'account_status': 'ACTIVE',
        'manager_invitation_id': code,
        'created_at': now,
        'updated_at': now,
      });
      batch.set(mappingRef, {
        'user_document_id': uid,
        'user_id': uid,
        'created_at': now,
      });
      batch.set(reservationRef, {'firebase_uid': uid, 'created_at': now});
      batch.set(assignmentRef, {
        'owner_id': invite['owner_id'],
        'firebase_uid': uid,
        'user_id': uid,
        'email': email,
        'full_name': invite['full_name'],
        'phone_number': invite['phone_number'] ?? '',
        'property_ids': properties.docs.map((property) => property.id).toList()
          ..sort(),
        'permissions': invite['permissions'],
        'status': 'ACTIVE',
        'account_status': 'ACTIVE',
        'invitation_id': code,
        'created_at': invite['created_at'],
        'updated_at': now,
      });
      for (final property in properties.docs) {
        batch.set(assignmentRef.collection('properties').doc(property.id), {
          'owner_id': invite['owner_id'],
          'property_id': property.id,
          'created_at': now,
        });
      }
      batch.update(inviteRef, {
        'status': 'USED',
        'manager_uid': uid,
        'used_at': now,
        'updated_at': now,
      });
      await batch.commit();
      await _auth.signOut();
    } on FirebaseAuthException catch (error) {
      throw ManagerException(_authError(error.code));
    } on FirebaseException catch (error) {
      throw ManagerException(_firestoreError(error));
    }
  }

  static String _authError(String code) => switch (code) {
    'email-already-in-use' =>
      'Email đã có tài khoản. Đăng nhập đúng email rồi nhập lại mã mời.',
    'invalid-email' => 'Email không hợp lệ.',
    'weak-password' => 'Mật khẩu quá yếu. Hãy chọn mật khẩu mạnh hơn.',
    'wrong-password' ||
    'invalid-credential' => 'Email hoặc mật khẩu không chính xác.',
    'too-many-requests' => 'Thử quá nhiều lần. Vui lòng đợi rồi thử lại.',
    _ => 'Không thể xác thực tài khoản ($code).',
  };

  static String _firestoreError(
    FirebaseException error,
  ) => switch (error.code) {
    'permission-denied' =>
      'Mã mời sai email, đã dùng, hết hạn hoặc tài khoản không đủ điều kiện.',
    'already-exists' =>
      'Tài khoản hoặc email đã được liên kết. Không thể đổi vai trò hiện có.',
    'unavailable' ||
    'deadline-exceeded' => 'Không thể kết nối. Có thể thử lại cùng lời mời.',
    _ => 'Không thể kích hoạt tài khoản (${error.code}).',
  };
}
