import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/auth_user.dart';

class FirestoreAuthDataSource {
  FirestoreAuthDataSource(this._firestore);

  final FirebaseFirestore _firestore;

  Future<Map<String, dynamic>?> loadProfile(String uid) async {
    const server = GetOptions(source: Source.server);
    final mapping = await _firestore
        .collection('AuthUidMappings')
        .doc(uid)
        .get(server);
    if (!mapping.exists) return null;
    final index = mapping.data()!;
    final id = index['user_document_id'];
    final userId = index['user_id'];
    if (id is! String || id.isEmpty || id.contains('/')) {
      throw const FormatException('Invalid user mapping');
    }
    final user = await _firestore.collection('Users').doc(id).get(server);
    final data = user.data();
    if (data == null ||
        data['firebase_uid'] != uid ||
        data['user_id'] != userId ||
        userId is! String ||
        userId.isEmpty) {
      throw const FormatException('Inconsistent user mapping');
    }
    if (data['role'] == 'TENANT') {
      final tenant = await _firestore
          .collection('Tenants')
          .doc(uid)
          .get(server);
      final tenantData = tenant.data();
      if (tenantData == null ||
          tenantData['user_id'] != id ||
          tenantData['tenant_id'] != uid ||
          tenantData['full_name'] != data['full_name'] ||
          tenantData['email'] != data['email'] ||
          tenantData['phone_number'] != data['phone_number'] ||
          tenantData['link_status'] != 'PENDING') {
        throw const FormatException('Inconsistent tenant profile');
      }
    }
    return {...data, 'userDocumentId': id};
  }

  Future<void> createRegistration({
    required UserRole role,
    required String uid,
    required String email,
    required String fullName,
    required String phoneNumber,
  }) async {
    if (role != UserRole.owner && role != UserRole.tenant) {
      throw ArgumentError.value(role, 'role', 'Unsupported registration role');
    }
    final batch = _firestore.batch();
    final now = FieldValue.serverTimestamp();
    batch.set(_firestore.collection('Users').doc(uid), {
      'user_id': uid,
      'firebase_uid': uid,
      'full_name': fullName,
      'email': email,
      'phone_number': phoneNumber,
      'role': role == UserRole.owner ? 'OWNER' : 'TENANT',
      'account_status': 'ACTIVE',
      'created_at': now,
      'updated_at': now,
    });
    batch.set(_firestore.collection('AuthUidMappings').doc(uid), {
      'user_document_id': uid,
      'user_id': uid,
      'created_at': now,
    });
    if (role == UserRole.tenant) {
      batch.set(_firestore.collection('Tenants').doc(uid), {
        'tenant_id': uid,
        'user_id': uid,
        'full_name': fullName,
        'email': email,
        'phone_number': phoneNumber,
        'identity_info': <String, dynamic>{},
        'created_at': now,
        'updated_at': now,
        'link_status': 'PENDING',
        'linked_at': null,
        'linked_by': null,
      });
    }
    batch.set(
      _firestore.collection('AuthEmailReservations').doc(email.toLowerCase()),
      {'firebase_uid': uid, 'created_at': now},
    );
    await batch.commit();
  }
}
