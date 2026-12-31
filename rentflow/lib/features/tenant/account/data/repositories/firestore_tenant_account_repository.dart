import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/tenant_profile.dart';
import '../../domain/repositories/tenant_account_repository.dart';

class FirestoreTenantAccountRepository implements TenantAccountRepository {
  FirestoreTenantAccountRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  @override
  Future<TenantProfile> getProfile(String userDocumentId) async {
    try {
      final authUser = _verifiedCurrentUser();
      final mappingSnapshot = await _db
          .collection('AuthUidMappings')
          .doc(authUser.uid)
          .get(const GetOptions(source: Source.server));
      final mapping = mappingSnapshot.data();
      if (mapping == null || mapping['user_document_id'] != userDocumentId) {
        throw const TenantProfileException(
          'Không tìm thấy tài khoản người dùng hiện tại.',
        );
      }
      final userSnapshot = await _db
          .collection('Users')
          .doc(userDocumentId)
          .get(const GetOptions(source: Source.server));
      final data = userSnapshot.data();
      if (data == null) {
        throw const TenantProfileException(
          'Không tìm thấy tài khoản người dùng hiện tại.',
        );
      }
      _validateAccount(data, mapping, authUser);
      final linkedProfiles = await _db
          .collection('Tenants')
          .where('user_id', isEqualTo: userDocumentId)
          .where('link_status', isEqualTo: 'LINKED')
          .get(const GetOptions(source: Source.server));
      final dates = <DateTime>{};
      final genders = <TenantGender>{};
      for (final document in linkedProfiles.docs) {
        final tenant = document.data();
        final ownerId = tenant['owner_id'];
        if (ownerId is! String || ownerId.isEmpty || ownerId.contains('/')) {
          throw const TenantProfileException(
            'Hồ sơ thuê liên kết không hợp lệ. Vui lòng liên hệ chủ nhà.',
          );
        }
        final identity = tenant['identity_info'];
        if (identity != null && identity is! Map<String, dynamic>) {
          throw const TenantProfileException(
            'Thông tin cá nhân trong hồ sơ thuê không hợp lệ.',
          );
        }
        final rawDate = (identity as Map<String, dynamic>?)?['date_of_birth'];
        final rawGender = identity?['gender'];
        if (rawDate != null && rawDate is! Timestamp ||
            rawGender != null && rawGender is! String) {
          throw const TenantProfileException(
            'Thông tin cá nhân trong hồ sơ thuê không hợp lệ.',
          );
        }
        if (rawDate is Timestamp) {
          final date = rawDate.toDate();
          dates.add(DateTime(date.year, date.month, date.day));
        }
        final gender = switch ((rawGender as String?)?.toUpperCase()) {
          'MALE' || 'NAM' => TenantGender.male,
          'FEMALE' || 'NỮ' => TenantGender.female,
          null || '' => null,
          _ => throw const TenantProfileException(
            'Giới tính trong hồ sơ thuê không hợp lệ.',
          ),
        };
        if (gender != null) genders.add(gender);
      }
      return _profileFrom(
        userDocumentId,
        data,
        birthDate: dates.length == 1 ? dates.single : null,
        gender: genders.length == 1 ? genders.single : null,
        birthDateConflict: dates.length > 1,
        genderConflict: genders.length > 1,
      );
    } on FirebaseException catch (error) {
      throw TenantProfileException(_messageFor(error));
    }
  }

  @override
  Future<TenantProfile> updateProfile(TenantProfile profile) async {
    final fullName = profile.fullName.trim();
    final phone = profile.phone.replaceAll(RegExp(r'[\s.]'), '');
    if (fullName.isEmpty || fullName.length > 120) {
      throw const TenantProfileException('Họ và tên không hợp lệ.');
    }
    if (!RegExp(r'^0\d{9}$').hasMatch(phone)) {
      throw const TenantProfileException(
        'Số điện thoại phải gồm 10 chữ số, bắt đầu bằng 0.',
      );
    }

    try {
      final authUser = _verifiedCurrentUser();
      final mappingRef = _db.collection('AuthUidMappings').doc(authUser.uid);
      final userRef = _db.collection('Users').doc(profile.userId);
      late TenantProfile savedProfile;
      await _db.runTransaction((transaction) async {
        final mappingSnapshot = await transaction.get(mappingRef);
        final mapping = mappingSnapshot.data();
        final userSnapshot = await transaction.get(userRef);
        final data = userSnapshot.data();
        if (mapping == null ||
            mapping['user_document_id'] != profile.userId ||
            data == null) {
          throw const TenantProfileException(
            'Không tìm thấy tài khoản người dùng hiện tại.',
          );
        }
        _validateAccount(data, mapping, authUser);
        transaction.update(userRef, {
          'full_name': fullName,
          'phone_number': phone,
          'updated_at': FieldValue.serverTimestamp(),
        });
        savedProfile = _profileFrom(
          profile.userId,
          {...data, 'full_name': fullName, 'phone_number': phone},
          birthDate: profile.birthDate,
          gender: profile.gender,
          birthDateConflict: profile.birthDateConflict,
          genderConflict: profile.genderConflict,
        );
      });
      return savedProfile;
    } on FirebaseException catch (error) {
      throw TenantProfileException(_messageFor(error));
    }
  }

  @override
  Future<TenantProfile> setNotificationsEnabled(
    String userId,
    bool enabled,
  ) async {
    throw const TenantProfileException('Tùy chọn thông báo chưa được kết nối.');
  }

  User _verifiedCurrentUser() {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified || user.email == null) {
      throw const TenantProfileException(
        'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      );
    }
    return user;
  }

  static void _validateAccount(
    Map<String, dynamic> data,
    Map<String, dynamic> mapping,
    User authUser,
  ) {
    final documentId = mapping['user_document_id'];
    final mappedUserId = mapping['user_id'];
    if (documentId is! String ||
        documentId.isEmpty ||
        documentId.contains('/') ||
        mappedUserId is! String ||
        mappedUserId.isEmpty ||
        data['user_id'] != mappedUserId ||
        data['firebase_uid'] != authUser.uid ||
        data['email'] != authUser.email ||
        data['role'] != 'TENANT' ||
        data['account_status'] != 'ACTIVE') {
      throw const TenantProfileException(
        'Tài khoản không hợp lệ hoặc không được phép truy cập.',
      );
    }
  }

  static TenantProfile _profileFrom(
    String userDocumentId,
    Map<String, dynamic> data, {
    DateTime? birthDate,
    TenantGender? gender,
    bool birthDateConflict = false,
    bool genderConflict = false,
  }) {
    final fullName = data['full_name'];
    final email = data['email'];
    final phone = data['phone_number'];
    if (fullName is! String ||
        fullName.trim().isEmpty ||
        email is! String ||
        email.isEmpty ||
        phone is! String) {
      throw const TenantProfileException('Thông tin tài khoản không hợp lệ.');
    }
    return TenantProfile(
      userId: userDocumentId,
      fullName: fullName,
      phone: phone,
      email: email,
      birthDate: birthDate,
      gender: gender,
      birthDateConflict: birthDateConflict,
      genderConflict: genderConflict,
      notificationsEnabled: null,
      extendedFieldsEditable: false,
      avatarEditable: false,
    );
  }

  static String _messageFor(FirebaseException error) => switch (error.code) {
    'permission-denied' =>
      'Firestore chưa cho phép thao tác hồ sơ tài khoản này.',
    'unauthenticated' => 'Phiên đăng nhập hết hạn. Vui lòng đăng nhập lại.',
    'unavailable' ||
    'deadline-exceeded' => 'Không thể kết nối máy chủ. Vui lòng thử lại.',
    _ => 'Không thể truy cập hồ sơ tài khoản. Vui lòng thử lại.',
  };
}
