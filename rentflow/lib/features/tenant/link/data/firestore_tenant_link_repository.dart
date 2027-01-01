import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/tenant_link_repository.dart';

class FirestoreTenantLinkRepository implements TenantLinkRepository {
  FirestoreTenantLinkRepository(this._db, this._auth);
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid =>
      _auth.currentUser?.uid ?? (throw StateError('Chưa đăng nhập.'));
  String _hash(String code) =>
      sha256.convert(utf8.encode(code.trim())).toString();

  @override
  Future<bool> isTenantLinked(String tenantId) async {
    final snapshot = await _db.collection('Tenants').doc(tenantId).get();
    final data = snapshot.data();
    return data?['link_status'] == 'LINKED' && data?['user_id'] is String;
  }

  @override
  Future<String> createInvitation(String tenantId, {String? contractId}) async {
    final uid = _uid;
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    final code = base64Url.encode(bytes).replaceAll('=', '');
    final id = _hash(code);
    final ref = _db.collection('TenantLinkInvitations').doc(id);
    final tenant = _db.collection('Tenants').doc(tenantId);
    String? selectedContractId = contractId;
    if (selectedContractId == null) {
      final profile = await _db
          .collection('Tenants')
          .doc(tenantId)
          .get(const GetOptions(source: Source.server));
      final legacyPrimaryId = profile.data()?['created_for_contract_id'];
      if (legacyPrimaryId is String) selectedContractId = legacyPrimaryId;
    }
    if (selectedContractId == null ||
        selectedContractId.isEmpty ||
        selectedContractId.contains('/')) {
      throw StateError('Không có hợp đồng đang hiệu lực để tạo mã liên kết.');
    }
    final contractIdToUse = selectedContractId;
    final contract = _db.collection('Contracts').doc(contractIdToUse);
    await _db.runTransaction((tx) async {
      final contractSnapshot = await tx.get(contract);
      final contractData = contractSnapshot.data();
      final endDate = contractData?['end_date'];
      if (contractData == null ||
          contractData['owner_id'] != uid ||
          contractData['tenant_id'] != tenantId ||
          contractData['archived'] == true ||
          contractData['contract_status'] != 'ACTIVE' ||
          endDate is! Timestamp ||
          !endDate.toDate().isAfter(DateTime.now())) {
        throw StateError(
          'Chỉ có thể tạo mã liên kết cho hợp đồng đang hiệu lực.',
        );
      }
      final snapshot = await tx.get(tenant);
      final data = snapshot.data();
      if (data == null || data['owner_id'] != uid) {
        throw StateError('Hồ sơ không thuộc Owner hiện tại.');
      }
      if (data['user_id'] != null || data['link_status'] == 'LINKED') {
        throw StateError('Hồ sơ đã liên kết tài khoản.');
      }
      tx.set(ref, {
        'owner_id': uid,
        'tenant_id': tenantId,
        'status': 'PENDING',
        'created_by': uid,
        'created_at': FieldValue.serverTimestamp(),
        'expires_at': Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 7)),
        ),
      });
    });
    return code;
  }

  @override
  Future<bool> submitInvitation(String code) async {
    final uid = _uid;
    final authUser = _auth.currentUser;
    if (authUser == null || !authUser.emailVerified || authUser.email == null) {
      throw StateError('Vui lòng xác minh email trước khi liên kết.');
    }
    final hash = _hash(code);
    final invite = _db.collection('TenantLinkInvitations').doc(hash);
    final request = invite.collection('requests').doc(uid);
    return _db.runTransaction<bool>((tx) async {
      final mappingSnapshot = await tx.get(
        _db.collection('AuthUidMappings').doc(uid),
      );
      final mapping = mappingSnapshot.data();
      final userDocumentId = mapping?['user_document_id'];
      final userId = mapping?['user_id'];
      if (userDocumentId is! String ||
          userDocumentId.isEmpty ||
          userDocumentId.contains('/') ||
          userId is! String ||
          userId.isEmpty) {
        throw StateError('Không thể xác minh ánh xạ tài khoản Tenant.');
      }
      final userSnapshot = await tx.get(
        _db.collection('Users').doc(userDocumentId),
      );
      final userData = userSnapshot.data();
      if (userData == null ||
          userData['firebase_uid'] != uid ||
          userData['user_id'] != userId ||
          userData['role'] != 'TENANT' ||
          userData['account_status'] != 'ACTIVE' ||
          userData['email'] != authUser.email ||
          userData['full_name'] is! String ||
          (userData['full_name'] as String).trim().isEmpty) {
        throw StateError('Không thể xác minh tài khoản Tenant.');
      }
      final inviteSnapshot = await tx.get(invite);
      final data = inviteSnapshot.data();
      if (data == null ||
          data['status'] != 'PENDING' ||
          !(data['expires_at'] as Timestamp).toDate().isAfter(DateTime.now())) {
        throw StateError(
          'Mã liên kết không hợp lệ, đã hết hạn hoặc đã được sử dụng.',
        );
      }
      // A Tenant invitation identifies an Owner-owned Tenant profile, not a
      // contract. Production Rules use the six-field invitation schema, so
      // Tenant submission must not depend on a contract_id field. The Owner
      // validates the active contract and profile before approving below.
      final previousRequest = await tx.get(request);
      if (previousRequest.exists) {
        final status = previousRequest.data()?['status'];
        if (status == 'PENDING') return false;
        if (status == 'APPROVED') return true;
        throw StateError('Yêu cầu liên kết này đã được xử lý.');
      }
      tx.set(request, {
        'firebase_uid': uid,
        'user_document_id': userDocumentId,
        'full_name': userData['full_name'],
        'email': userData['email'],
        'status': 'PENDING',
        'created_at': FieldValue.serverTimestamp(),
      });
      tx.update(invite, {
        'status': 'CLAIMED',
        'requested_by': uid,
        'claimed_at': FieldValue.serverTimestamp(),
      });
      return false;
    });
  }

  @override
  Future<List<Map<String, dynamic>>> invitationsForTenant(
    String tenantId,
  ) async {
    final result = await _db
        .collection('TenantLinkInvitations')
        .where('tenant_id', isEqualTo: tenantId)
        .where('owner_id', isEqualTo: _uid)
        .get();
    return result.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> requestsForInvitation(
    String invitationId,
  ) async {
    final result = await _db
        .collection('TenantLinkInvitations')
        .doc(invitationId)
        .collection('requests')
        .get();
    return result.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  @override
  Future<void> approveRequest(
    String invitationId,
    String tenantUid, {
    String? contractId,
  }) async {
    final uid = _uid;
    final invite = _db.collection('TenantLinkInvitations').doc(invitationId);
    final request = invite.collection('requests').doc(tenantUid);
    await _db.runTransaction((tx) async {
      final i = await tx.get(invite);
      final r = await tx.get(request);
      final data = i.data();
      final req = r.data();
      if (data == null ||
          data['owner_id'] != uid ||
          data['status'] != 'CLAIMED' ||
          req == null ||
          req['status'] != 'PENDING' ||
          req['firebase_uid'] != tenantUid ||
          req['user_document_id'] is! String ||
          (req['user_document_id'] as String).isEmpty) {
        throw StateError('Yêu cầu liên kết không còn hợp lệ.');
      }
      final tenantRef = _db
          .collection('Tenants')
          .doc(data['tenant_id'] as String);
      final tenantSnapshot = await tx.get(tenantRef);
      // The deployed six-field invitation format has no contract_id. Prefer
      // the Owner's currently opened contract, then the invitation's optional
      // newer field, and finally the profile's primary contract. Validate the
      // selected contract in this approval transaction.
      final invitationContractId = contractId ?? data['contract_id'];
      final profileContractId = tenantSnapshot
          .data()?['created_for_contract_id'];
      final selectedContractId = invitationContractId is String
          ? invitationContractId
          : profileContractId;
      final contractSnapshot =
          selectedContractId is String &&
              selectedContractId.isNotEmpty &&
              !selectedContractId.contains('/')
          ? await tx.get(_db.collection('Contracts').doc(selectedContractId))
          : null;
      final contract = contractSnapshot?.data();
      final endDate = contract?['end_date'];
      final tenantData = tenantSnapshot.data();
      if (tenantData == null ||
          tenantData['owner_id'] != uid ||
          tenantData['user_id'] != null ||
          contract == null ||
          contract['owner_id'] != uid ||
          contract['tenant_id'] != data['tenant_id'] ||
          contract['archived'] == true ||
          contract['contract_status'] != 'ACTIVE' ||
          endDate is! Timestamp ||
          !endDate.toDate().isAfter(DateTime.now())) {
        throw StateError('Hồ sơ đã liên kết hoặc không thuộc Owner.');
      }
      tx.update(tenantRef, {
        'user_id': req['user_document_id'],
        'link_status': 'LINKED',
        'link_invitation_id': invitationId,
        'linked_at': FieldValue.serverTimestamp(),
        'linked_by': uid,
        'updated_at': FieldValue.serverTimestamp(),
      });
      tx.update(request, {
        'status': 'APPROVED',
        'approved_at': FieldValue.serverTimestamp(),
      });
      tx.update(invite, {
        'status': 'USED',
        'used_at': FieldValue.serverTimestamp(),
        'approved_uid': tenantUid,
      });
    });
  }

  @override
  Future<void> cancelInvitation(String invitationId) async {
    final ref = _db.collection('TenantLinkInvitations').doc(invitationId);
    await _db.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      if (snapshot.data()?['owner_id'] != _uid ||
          !['PENDING', 'CLAIMED'].contains(snapshot.data()?['status'])) {
        throw StateError('Chỉ lời mời đang chờ của bạn mới được hủy.');
      }
      tx.update(ref, {
        'status': 'CANCELLED',
        'cancelled_at': FieldValue.serverTimestamp(),
      });
    });
  }
}
