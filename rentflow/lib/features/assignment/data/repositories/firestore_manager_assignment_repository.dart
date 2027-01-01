import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/manager_assignment.dart';
import '../../domain/repositories/manager_assignment_repository.dart';

/// Firestore-backed staff directory. Invitation IDs are 256-bit random
/// one-time activation codes; Firestore Rules bind activation to the invited
/// email and the signed-in, verified Firebase UID.
class FirestoreManagerAssignmentRepository
    implements ManagerAssignmentRepository {
  FirestoreManagerAssignmentRepository(this._firestore, this._auth);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const _server = GetOptions(source: Source.server);

  CollectionReference<Map<String, dynamic>> get _assignments =>
      _firestore.collection('ManagerAssignments');
  CollectionReference<Map<String, dynamic>> get _invitations =>
      _firestore.collection('ManagerInvitations');

  String _requireOwner(String ownerId) {
    final user = _auth.currentUser;
    if (user == null || user.uid != ownerId || !user.emailVerified) {
      throw const ManagerException('Phiên chủ nhà không hợp lệ.');
    }
    return user.uid;
  }

  @override
  Future<ManagerDirectory> getDirectory(String ownerId) async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw const ManagerException('Phiên đăng nhập không hợp lệ.');
    }
    if (user.uid != ownerId) {
      final ownAssignment = await _assignments.doc(user.uid).get(_server);
      if (!ownAssignment.exists ||
          ownAssignment.data()?['owner_id'] != ownerId ||
          ownAssignment.data()?['status'] != 'ACTIVE') {
        throw const ManagerException('Không có quyền xem nhà trọ này.');
      }
      final properties = await ownAssignment.reference
          .collection('properties')
          .get(_server);
      final propertyRecords = <ManagerProperty>[];
      for (final assignment in properties.docs) {
        final property = await _firestore
            .collection('Properties')
            .doc(assignment.id)
            .get(_server);
        final data = property.data();
        if (property.exists && data?['owner_id'] == ownerId) {
          propertyRecords.add(
            ManagerProperty(
              id: property.id,
              name: data?['property_name'] as String? ?? 'Nhà trọ',
            ),
          );
        }
      }
      final manager = await _assignment(ownAssignment);
      return ManagerDirectory(managers: [manager], properties: propertyRecords);
    }
    _requireOwner(ownerId);
    final results = await Future.wait([
      _assignments
          .where('owner_id', isEqualTo: ownerId)
          .get(const GetOptions(source: Source.server)),
      _invitations
          .where('owner_id', isEqualTo: ownerId)
          .get(const GetOptions(source: Source.server)),
      _firestore
          .collection('Properties')
          .where('owner_id', isEqualTo: ownerId)
          .get(const GetOptions(source: Source.server)),
    ]);
    final active = results[0];
    final pending = results[1];
    final properties = results[2];
    final managers = <ManagerAssignment>[];
    for (final doc in active.docs) {
      managers.add(await _assignment(doc));
    }
    for (final doc in pending.docs) {
      if (doc.data()['status'] == 'PENDING' ||
          doc.data()['status'] == 'REVOKED') {
        managers.add(await _invitation(doc));
      }
    }
    return ManagerDirectory(
      managers: managers,
      properties: [
        for (final doc in properties.docs)
          ManagerProperty(
            id: doc.id,
            name: (doc.data()['property_name'] as String?) ?? 'Nhà trọ',
          ),
      ],
    );
  }

  @override
  Future<ManagerAssignment?> getManager(String managerId) async {
    final current = _auth.currentUser;
    if (current == null || !current.emailVerified) {
      throw const ManagerException('Phiên đăng nhập không hợp lệ.');
    }
    // Invitation IDs are exactly 32 random bytes encoded as 64 lowercase hex
    // characters. Every other ID is a Firebase UID and must be read from the
    // assignment collection. This avoids probing an absent Assignment (which
    // Rules correctly deny) for a pending invitation, and avoids probing an
    // invitation with a Manager UID when an Owner opens active Manager detail.
    final isInvitationCode = RegExp(r'^[0-9a-f]{64}$').hasMatch(managerId);
    if (!isInvitationCode) {
      final manager = await _assignments
          .doc(managerId)
          .get(const GetOptions(source: Source.server));
      if (manager.exists) return _assignment(manager);
    }
    // Pending invitations are only addressable with the unguessable code.
    final invitation = await _invitations
        .doc(managerId)
        .get(const GetOptions(source: Source.server));
    if (!invitation.exists) return null;
    final data = invitation.data()!;
    if (data['owner_id'] != current.uid) {
      throw const ManagerException('Không tìm thấy quản lý viên.');
    }
    return _invitation(invitation);
  }

  @override
  Stream<ManagerAssignment?> watchManager(String managerId) {
    final controller = StreamController<ManagerAssignment?>();
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? assignment;
    StreamSubscription<User?>? authChanges;
    var stopped = false;

    Future<void> stop() async {
      if (stopped) return;
      stopped = true;
      await assignment?.cancel();
      await authChanges?.cancel();
      if (!controller.isClosed) await controller.close();
    }

    controller.onListen = () {
      final session = _auth.currentUser;
      if (session == null ||
          !session.emailVerified ||
          session.uid != managerId) {
        controller.addError(
          const ManagerException('Phiên quản lý viên không hợp lệ.'),
        );
        unawaited(stop());
        return;
      }
      authChanges = _auth.authStateChanges().listen(
        (current) {
          if (!stopped && current?.uid != session.uid) unawaited(stop());
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!stopped) controller.addError(error, stackTrace);
        },
      );
      assignment = _assignments
          .doc(managerId)
          .snapshots()
          .listen(
            (snapshot) async {
              if (stopped || _auth.currentUser?.uid != session.uid) return;
              try {
                final value = snapshot.exists
                    ? await _assignment(snapshot)
                    : null;
                if (!stopped && _auth.currentUser?.uid == session.uid) {
                  controller.add(value);
                }
              } catch (error, stackTrace) {
                if (!stopped && _auth.currentUser?.uid == session.uid) {
                  controller.addError(error, stackTrace);
                  unawaited(stop());
                }
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!stopped && _auth.currentUser?.uid == session.uid) {
                controller.addError(error, stackTrace);
                unawaited(stop());
              }
            },
          );
    };
    controller.onCancel = stop;
    return controller.stream;
  }

  @override
  Future<ManagerAssignment> create(String ownerId, ManagerDraft draft) async {
    _requireOwner(ownerId);
    final propertyIds = draft.propertyIds.isEmpty
        ? {if (draft.propertyId case final id?) id}
        : draft.propertyIds;
    if (propertyIds.isEmpty || propertyIds.any((id) => id.trim().isEmpty)) {
      throw const ManagerException('Chọn ít nhất một nhà trọ.');
    }
    final email = draft.email.trim().toLowerCase();
    if (email.isEmpty || email.contains('/')) {
      throw const ManagerException('Email không hợp lệ.');
    }
    final existing = await _invitations
        .where('owner_id', isEqualTo: ownerId)
        .where('email', isEqualTo: email)
        .where('status', isEqualTo: 'PENDING')
        .limit(1)
        .get(const GetOptions(source: Source.server));
    if (existing.docs.isNotEmpty) {
      throw const ManagerException('Email đang có lời mời chờ kích hoạt.');
    }

    final code = _newActivationCode();
    final ref = _invitations.doc(code);
    final now = FieldValue.serverTimestamp();
    final batch = _firestore.batch();
    batch.set(ref, {
      'owner_id': ownerId,
      'email': email,
      'full_name': draft.fullName.trim(),
      'phone_number': draft.phone.trim(),
      'property_ids': propertyIds.toList()..sort(),
      'primary_property_id': propertyIds.first,
      'permissions': draft.permissions.map((p) => p.name).toList()..sort(),
      'status': 'PENDING',
      'created_by': ownerId,
      'created_at': now,
      'updated_at': now,
      'expires_at': Timestamp.fromDate(
        DateTime.now().add(const Duration(days: 7)),
      ),
    });
    for (final propertyId in propertyIds) {
      batch.set(ref.collection('properties').doc(propertyId), {
        'owner_id': ownerId,
        'property_id': propertyId,
        'created_at': now,
      });
    }
    await batch.commit();
    return ManagerAssignment(
      id: code,
      ownerId: ownerId,
      fullName: draft.fullName.trim(),
      email: email,
      phone: draft.phone.trim(),
      propertyId: propertyIds.first,
      propertyIds: Set.of(propertyIds),
      permissions: Set.of(draft.permissions),
      status: ManagerStatus.pending,
      createdAt: DateTime.now(),
      isInvitation: true,
      activationCode: code,
    );
  }

  @override
  Future<ManagerAssignment> update(ManagerAssignment manager) async {
    _requireOwner(manager.ownerId);
    // Pending and revoked invitations are stored by their opaque invitation
    // code. Do not probe ManagerAssignments first: an absent assignment is
    // intentionally unreadable to Owners under Security Rules.
    final pending = manager.isInvitation;
    final ref = pending
        ? _invitations.doc(manager.id)
        : _assignments.doc(manager.id);
    final snapshot = await ref.get(const GetOptions(source: Source.server));
    if (!snapshot.exists || snapshot.data()?['owner_id'] != manager.ownerId) {
      throw const ManagerException('Không tìm thấy quản lý viên.');
    }
    final targetProperties = manager.assignedPropertyIds;
    final existing = await ref
        .collection('properties')
        .get(const GetOptions(source: Source.server));
    final current = {for (final doc in existing.docs) doc.id};
    final updates = {
      'full_name': manager.fullName.trim(),
      'phone_number': manager.phone.trim(),
      'property_ids': targetProperties.toList()..sort(),
      if (pending) 'primary_property_id': targetProperties.first,
      'permissions': manager.permissions.map((p) => p.name).toList()..sort(),
      'status': pending
          ? (manager.status == ManagerStatus.revoked ||
                    manager.status == ManagerStatus.suspended
                ? 'REVOKED'
                : 'PENDING')
          : manager.status == ManagerStatus.suspended
          ? 'SUSPENDED'
          : manager.status == ManagerStatus.revoked
          ? 'REVOKED'
          : 'ACTIVE',
      'updated_at': FieldValue.serverTimestamp(),
    };

    // A permission or profile-only change on a pending invitation is a
    // single-document operation. Keep it a single-document update so the
    // write exactly matches the Owner update allowed by ManagerInvitations
    // Rules; membership writes are only needed when the assigned scope changes.
    if (pending &&
        current.length == targetProperties.length &&
        current.containsAll(targetProperties)) {
      await ref.update(updates);
      return manager;
    }

    final batch = _firestore.batch();
    batch.update(ref, updates);
    for (final id in current.difference(targetProperties)) {
      batch.delete(ref.collection('properties').doc(id));
    }
    for (final id in targetProperties.difference(current)) {
      batch.set(ref.collection('properties').doc(id), {
        'owner_id': manager.ownerId,
        'property_id': id,
        'created_at': FieldValue.serverTimestamp(),
      });
    }
    if (!pending && manager.status != ManagerStatus.revoked) {
      final notificationId = '${manager.id}_ASSIGNMENT_UPDATED';
      batch.set(_firestore.collection('Notifications').doc(notificationId), {
        'notification_id': notificationId,
        'notification_type': 'MANAGER_ASSIGNMENT_UPDATED',
        'recipient_role': 'MANAGER',
        'recipient_manager_id': manager.id,
        'owner_id': manager.ownerId,
        'title': 'Phân công hoặc quyền đã thay đổi',
        'body': 'Chủ nhà vừa cập nhật nhà trọ hoặc quyền truy cập của bạn.',
        'is_read': false,
        'read_at': null,
        'created_at': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    return manager;
  }

  @override
  Future<ManagerAssignment> updateOwnProfile({
    required String managerId,
    required String fullName,
    required String phone,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.uid != managerId || !user.emailVerified) {
      throw const ManagerException('Phiên quản lý viên không hợp lệ.');
    }
    final name = fullName.trim();
    final normalizedPhone = phone.replaceAll(RegExp(r'\s'), '');
    if (name.length < 2 ||
        name.length > 120 ||
        (normalizedPhone.isNotEmpty &&
            !RegExp(r'^0\d{9}$').hasMatch(normalizedPhone))) {
      throw const FormatException('Họ tên hoặc số điện thoại không hợp lệ.');
    }
    final assignmentRef = _assignments.doc(managerId);
    final userRef = _firestore.collection('Users').doc(managerId);
    await _firestore.runTransaction((transaction) async {
      final assignment = await transaction.get(assignmentRef);
      final profile = await transaction.get(userRef);
      final assignmentData = assignment.data();
      final profileData = profile.data();
      if (!assignment.exists ||
          assignmentData?['status'] != 'ACTIVE' ||
          assignmentData?['account_status'] != 'ACTIVE' ||
          assignmentData?['firebase_uid'] != managerId ||
          !profile.exists ||
          profileData?['firebase_uid'] != managerId ||
          profileData?['role'] != 'MANAGER' ||
          profileData?['account_status'] != 'ACTIVE' ||
          profileData?['email'] != user.email) {
        throw const ManagerException('Tài khoản Manager không còn hoạt động.');
      }
      transaction.update(assignmentRef, {
        'full_name': name,
        'phone_number': normalizedPhone,
        'updated_at': FieldValue.serverTimestamp(),
      });
      transaction.update(userRef, {
        'full_name': name,
        'phone_number': normalizedPhone,
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
    if (_auth.currentUser?.uid != managerId) {
      throw const ManagerException('Phiên đăng nhập đã thay đổi.');
    }
    final updated = await assignmentRef.get(_server);
    return _assignment(updated);
  }

  Future<ManagerAssignment> _assignment(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data()!;
    final properties = await doc.reference
        .collection('properties')
        .get(const GetOptions(source: Source.server));
    final propertyIds = {for (final property in properties.docs) property.id};
    return ManagerAssignment(
      id: doc.id,
      ownerId: data['owner_id'] as String,
      fullName: data['full_name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      phone: data['phone_number'] as String? ?? '',
      propertyId: propertyIds.firstOrNull ?? '',
      propertyIds: propertyIds,
      permissions: _permissions(data['permissions']),
      status: switch (data['status']) {
        'SUSPENDED' => ManagerStatus.suspended,
        'REVOKED' => ManagerStatus.revoked,
        _ => ManagerStatus.active,
      },
      createdAt: _date(data['created_at']),
    );
  }

  Future<ManagerAssignment> _invitation(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data()!;
    final properties = await doc.reference
        .collection('properties')
        .get(const GetOptions(source: Source.server));
    final propertyIds = {for (final property in properties.docs) property.id};
    return ManagerAssignment(
      id: doc.id,
      ownerId: data['owner_id'] as String,
      fullName: data['full_name'] as String? ?? '',
      email: data['email'] as String? ?? '',
      phone: data['phone_number'] as String? ?? '',
      propertyId: propertyIds.firstOrNull ?? '',
      propertyIds: propertyIds,
      permissions: _permissions(data['permissions']),
      status: data['status'] == 'REVOKED'
          ? ManagerStatus.revoked
          : ManagerStatus.pending,
      createdAt: _date(data['created_at']),
      isInvitation: true,
    );
  }

  static Set<ManagerPermission> _permissions(Object? raw) => {
    for (final permission in raw is List ? raw.whereType<String>() : <String>[])
      if (ManagerPermission.values.any((value) => value.name == permission))
        ManagerPermission.values.firstWhere(
          (value) => value.name == permission,
        ),
  };

  static DateTime _date(Object? value) => value is Timestamp
      ? value.toDate()
      : value is DateTime
      ? value
      : DateTime.fromMillisecondsSinceEpoch(0);

  static String _newActivationCode() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }
}
