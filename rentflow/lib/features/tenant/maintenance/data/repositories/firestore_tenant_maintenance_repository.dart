import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../lifecycle/data/lifecycle_api_data_source.dart';
import '../../domain/entities/tenant_maintenance.dart';
import '../../domain/repositories/tenant_maintenance_repository.dart';
import '../models/maintenance_request_model.dart';

class FirestoreTenantMaintenanceRepository
    implements TenantMaintenanceRepository {
  FirestoreTenantMaintenanceRepository(this._db, this._auth, {LifecycleApiDataSource? lifecycleApi})
    : _lifecycleApi = lifecycleApi;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final LifecycleApiDataSource? _lifecycleApi;

  static const _server = GetOptions(source: Source.server);

  @override
  Future<List<TenantMaintenanceRoom>> getRooms(String tenantId) async {
    final session = await _requireSession(tenantId);
    final profiles = await _linkedProfiles(session.userDocumentId);
    final rooms = <String, TenantMaintenanceRoom>{};
    for (final profile in profiles) {
      final tenant = profile.data();
      final ownerId = _requiredString(tenant, 'owner_id');
      final businessTenantId = _requiredString(tenant, 'tenant_id');
      if (businessTenantId != profile.id) {
        throw const FormatException('Hồ sơ thuê không khớp mã tài liệu.');
      }
      final contracts = await _contractsFor(businessTenantId, ownerId);
      for (final contract in contracts.docs) {
        final data = contract.data();
        if (!_isCurrentActiveContract(data, businessTenantId, ownerId)) {
          continue;
        }
        final roomId = _requiredString(data, 'room_id');
        final room = await _db.collection('Rooms').doc(roomId).get(_server);
        _checkSession(session.uid);
        if (!room.exists ||
            room.data()?['property_id'] != data['property_id']) {
          continue;
        }
        final code = room.data()?['room_number'];
        rooms[roomId] = TenantMaintenanceRoom(
          id: roomId,
          code: code is String && code.trim().isNotEmpty ? code.trim() : roomId,
        );
      }
    }
    _checkSession(session.uid);
    return rooms.values.toList()..sort((a, b) => a.code.compareTo(b.code));
  }

  @override
  Future<List<TenantMaintenanceRequest>> getRequests(String tenantId) async {
    final session = await _requireSession(tenantId);
    final profiles = await _linkedProfiles(session.userDocumentId);
    final requests = <String, TenantMaintenanceRequest>{};
    for (final profile in profiles) {
      final rows = await _db
          .collection('MaintenanceRequests')
          .where('tenant_id', isEqualTo: profile.id)
          .get(_server);
      _checkSession(session.uid);
      for (final doc in rows.docs) {
        requests[doc.id] = MaintenanceRequestModel.fromMap(
          documentId: doc.id,
          data: doc.data(),
        );
      }
    }
    return _sort(requests.values);
  }

  @override
  Stream<List<TenantMaintenanceRequest>> watchRequests(String tenantId) {
    final controller = StreamController<List<TenantMaintenanceRequest>>();
    final requestSubscriptions =
        <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
    profileSubscription;
    StreamSubscription<User?>? authSubscription;
    final documents = <String, QuerySnapshot<Map<String, dynamic>>>{};
    var stopped = false;
    var generation = 0;

    Future<void> stop() async {
      if (stopped) return;
      stopped = true;
      generation++;
      await profileSubscription?.cancel();
      await authSubscription?.cancel();
      for (final subscription in requestSubscriptions) {
        await subscription.cancel();
      }
      requestSubscriptions.clear();
      if (!controller.isClosed) await controller.close();
    }

    controller.onListen = () async {
      try {
        final session = await _requireSession(tenantId);
        authSubscription = _auth.authStateChanges().listen(
          (current) {
            if (!stopped && current?.uid != session.uid) {
              controller.addError(StateError('Phiên đăng nhập đã kết thúc.'));
              unawaited(stop());
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!stopped) controller.addError(error, stackTrace);
          },
        );
        profileSubscription = _db
            .collection('Tenants')
            .where('user_id', isEqualTo: session.userDocumentId)
            .where('link_status', isEqualTo: 'LINKED')
            .snapshots()
            .listen(
              (profiles) async {
                if (stopped || _auth.currentUser?.uid != session.uid) return;
                final currentGeneration = ++generation;
                for (final subscription in requestSubscriptions) {
                  await subscription.cancel();
                }
                requestSubscriptions.clear();
                documents.clear();
                if (profiles.docs.isEmpty) {
                  if (!controller.isClosed) controller.add(const []);
                  return;
                }
                for (final profile in profiles.docs) {
                  if (profile.data()['tenant_id'] != profile.id) {
                    throw const FormatException(
                      'Hồ sơ thuê không khớp mã tài liệu.',
                    );
                  }
                  final subscription = _db
                      .collection('MaintenanceRequests')
                      .where('tenant_id', isEqualTo: profile.id)
                      .snapshots()
                      .listen(
                        (snapshot) {
                          if (stopped ||
                              generation != currentGeneration ||
                              _auth.currentUser?.uid != session.uid) {
                            return;
                          }
                          documents[profile.id] = snapshot;
                          final mapped = <String, TenantMaintenanceRequest>{};
                          for (final result in documents.values) {
                            for (final doc in result.docs) {
                              mapped[doc.id] = MaintenanceRequestModel.fromMap(
                                documentId: doc.id,
                                data: doc.data(),
                              );
                            }
                          }
                          controller.add(_sort(mapped.values));
                        },
                        onError: (Object error, StackTrace stackTrace) {
                          if (!stopped && generation == currentGeneration) {
                            controller.addError(error, stackTrace);
                          }
                        },
                      );
                  requestSubscriptions.add(subscription);
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!stopped) controller.addError(error, stackTrace);
              },
            );
      } catch (error, stackTrace) {
        if (!stopped) controller.addError(error, stackTrace);
      }
    };
    controller.onCancel = stop;
    return controller.stream;
  }

  @override
  Stream<TenantMaintenanceRequest?> watchRequest(
    String tenantId,
    String requestId,
  ) => watchRequests(tenantId).map((requests) {
    for (final request in requests) {
      if (request.id == requestId) return request;
    }
    return null;
  });

  @override
  Future<String> submit(MaintenanceRequestDraft draft) async {
    if (draft.imagePaths.isNotEmpty) {
      throw const MaintenanceSubmissionException(
        'Đính kèm ảnh hiện chưa được hỗ trợ lưu trữ. Hãy gửi yêu cầu không kèm ảnh.',
      );
    }
    final session = await _requireSession(draft.tenantId);
    final requestId = draft.requestId;
    if (requestId == null || requestId.isEmpty || requestId.contains('/')) {
      throw const MaintenanceSubmissionException(
        'Không thể khởi tạo mã yêu cầu. Vui lòng thử lại.',
      );
    }
    final profiles = await _linkedProfiles(session.userDocumentId);
    ({
      QueryDocumentSnapshot<Map<String, dynamic>> profile,
      QueryDocumentSnapshot<Map<String, dynamic>> contract,
    })?
    selected;
    for (final profile in profiles) {
      final tenant = profile.data();
      if (tenant['tenant_id'] != profile.id) continue;
      final ownerId = tenant['owner_id'];
      if (ownerId is! String) continue;
      final contracts = await _contractsFor(profile.id, ownerId);
      for (final contract in contracts.docs) {
        final data = contract.data();
        if (data['room_id'] == draft.roomId &&
            _isCurrentActiveContract(data, profile.id, ownerId)) {
          if (selected != null) {
            throw const MaintenanceSubmissionException(
              'Không thể xác định duy nhất hồ sơ thuê của phòng này.',
            );
          }
          selected = (profile: profile, contract: contract);
        }
      }
    }
    final match = selected;
    if (match == null) {
      throw const MaintenanceSubmissionException(
        'Bạn không có hợp đồng đang hiệu lực cho phòng này.',
      );
    }

    final room = await _db.collection('Rooms').doc(draft.roomId).get(_server);
    final contractData = match.contract.data();
    if (!room.exists ||
        room.data()?['property_id'] != contractData['property_id']) {
      throw const MaintenanceSubmissionException(
        'Phòng không còn khớp với hợp đồng thuê.',
      );
    }
    final roomCode = room.data()?['room_number'];
    if (roomCode is! String || roomCode.trim().isEmpty) {
      throw const MaintenanceSubmissionException(
        'Không thể xác minh mã phòng hiện tại.',
      );
    }
    _checkSession(session.uid);

    final requestRef = _db.collection('MaintenanceRequests').doc(requestId);
    final ownerNotificationRef = _db
        .collection('Notifications')
        .doc('${requestId}_MAINTENANCE_OWNER');
    final description = draft.description.trim();
    final issue = MaintenanceRequestModel.issueTypeToStorage(draft.issueType);
    final title = switch (draft.issueType) {
      MaintenanceIssueType.water => 'Nước',
      MaintenanceIssueType.electricity => 'Điện',
      MaintenanceIssueType.airConditioner => 'Điều hòa',
      MaintenanceIssueType.doorLock => 'Cửa, khóa',
      MaintenanceIssueType.internet => 'Internet',
      MaintenanceIssueType.other => 'Khác',
    };
    try {
      await _db.runTransaction<void>((transaction) async {
        _checkSession(session.uid);
        final existing = await transaction.get(requestRef);
        if (existing.exists) {
          final data = existing.data()!;
          if (data['tenant_id'] == match.profile.id &&
              data['room_id'] == draft.roomId &&
              data['issue_type'] == issue &&
              data['description'] == description) {
            return;
          }
          throw const MaintenanceSubmissionException(
            'Mã yêu cầu đã được sử dụng cho nội dung khác.',
          );
        }
        final profile = await transaction.get(match.profile.reference);
        final contract = await transaction.get(match.contract.reference);
        final currentRoom = await transaction.get(room.reference);
        _checkSession(session.uid);
        final profileData = profile.data();
        final currentContract = contract.data();
        if (!profile.exists ||
            profileData == null ||
            profileData['user_id'] != session.userDocumentId ||
            profileData['link_status'] != 'LINKED' ||
            !contract.exists ||
            currentContract == null ||
            !_isCurrentActiveContract(
              currentContract,
              match.profile.id,
              _requiredString(profileData, 'owner_id'),
            ) ||
            currentContract['room_id'] != draft.roomId ||
            currentContract['property_id'] != contractData['property_id'] ||
            !currentRoom.exists ||
            currentRoom.data()?['property_id'] !=
                currentContract['property_id'] ||
            currentRoom.data()?['room_number'] != roomCode) {
          throw const MaintenanceSubmissionException(
            'Hợp đồng hoặc phòng đã thay đổi. Tải lại thông tin rồi thử lại.',
          );
        }
        final createdAt = FieldValue.serverTimestamp();
        transaction.set(requestRef, {
          'request_id': requestId,
          'property_id': currentContract['property_id'],
          'room_id': draft.roomId,
          'room_code': roomCode.trim(),
          'tenant_id': match.profile.id,
          'issue_type': issue,
          'title': title,
          'description': description,
          'request_status': 'PENDING',
          'created_at': createdAt,
          'updated_at': createdAt,
          'completed_at': null,
          'image_url': '',
          'manager_id': '',
          'resolution_note': '',
        });
        transaction.set(ownerNotificationRef, {
          'notification_id': ownerNotificationRef.id,
          'notification_type': 'MAINTENANCE_REQUEST_CREATED',
          'recipient_user_id': _requiredString(profileData, 'owner_id'),
          'recipient_role': 'OWNER',
          'owner_id': _requiredString(profileData, 'owner_id'),
          'tenant_id': match.profile.id,
          'maintenance_request_id': requestId,
          'title': 'Yêu cầu sửa chữa mới',
          'body': 'Người thuê đã gửi một yêu cầu sửa chữa.',
          'is_read': false,
          'read_at': null,
          'created_at': createdAt,
        });
      });
      _checkSession(session.uid);
      return requestId;
    } on FirebaseException catch (error) {
      throw MaintenanceSubmissionException(
        'Không thể gửi yêu cầu sửa chữa (${error.code}).',
      );
    }
  }

  @override
  Future<void> cancelPending(String requestId) async {
    if (requestId.isEmpty || requestId.contains('/')) {
      throw const MaintenanceSubmissionException('Mã yêu cầu không hợp lệ.');
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null || !_auth.currentUser!.emailVerified) {
      throw const MaintenanceSubmissionException('Vui lòng đăng nhập lại.');
    }
    final api = _lifecycleApi;
    if (api == null) {
      throw const MaintenanceSubmissionException('Chưa cấu hình Hybrid Backend.');
    }
    try {
      final result = await api.cancelMaintenanceRequest(requestId);
      if (result != 'CANCELLED') {
        throw const MaintenanceSubmissionException('Backend chưa xác nhận yêu cầu đã hủy.');
      }
      _checkSession(uid);
    } on MaintenanceSubmissionException {
      rethrow;
    } catch (error) {
      throw MaintenanceSubmissionException('Không thể hủy yêu cầu: $error');
    }
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _linkedProfiles(
    String userDocumentId,
  ) async {
    final profiles = await _db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .get(_server);
    for (final profile in profiles.docs) {
      if (_requiredString(profile.data(), 'tenant_id') != profile.id) {
        throw const FormatException('Hồ sơ thuê không khớp mã tài liệu.');
      }
    }
    return profiles.docs;
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _contractsFor(
    String tenantId,
    String ownerId,
  ) => _db
      .collection('Contracts')
      .where('tenant_id', isEqualTo: tenantId)
      .where('owner_id', isEqualTo: ownerId)
      .get(_server);

  bool _isCurrentActiveContract(
    Map<String, dynamic> data,
    String tenantId,
    String ownerId,
  ) {
    final start = data['start_date'];
    final end = data['end_date'];
    final now = DateTime.now();
    return data['contract_status'] == 'ACTIVE' &&
        data['tenant_id'] == tenantId &&
        data['representative_tenant_id'] == tenantId &&
        data['owner_id'] == ownerId &&
        start is Timestamp &&
        end is Timestamp &&
        !now.isBefore(start.toDate()) &&
        !now.isAfter(end.toDate());
  }

  Future<_TenantSession> _requireSession(String requestedAccountId) async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw const MaintenanceSubmissionException(
        'Phiên Tenant đã hết hạn hoặc chưa xác minh email.',
      );
    }
    final userDocumentId = await _userDocumentId(user.uid);
    _checkSession(user.uid);
    if (requestedAccountId != user.uid &&
        requestedAccountId != userDocumentId) {
      throw const MaintenanceSubmissionException(
        'Tài khoản không khớp với hồ sơ Tenant đang đăng nhập.',
      );
    }
    return _TenantSession(user.uid, userDocumentId);
  }

  Future<String> _userDocumentId(String uid) async {
    final mapping = await _db
        .collection('AuthUidMappings')
        .doc(uid)
        .get(_server);
    _checkSession(uid);
    final id = mapping.data()?['user_document_id'];
    if (id is! String || id.isEmpty || id.contains('/')) {
      throw const MaintenanceSubmissionException(
        'Không thể xác minh tài khoản Tenant.',
      );
    }
    return id;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw const MaintenanceSubmissionException(
        'Phiên đăng nhập đã thay đổi. Vui lòng tải lại yêu cầu.',
      );
    }
  }

  List<TenantMaintenanceRequest> _sort(
    Iterable<TenantMaintenanceRequest> requests,
  ) => requests.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  String _requiredString(Map<String, dynamic> data, String field) {
    final value = data[field];
    if (value is String && value.trim().isNotEmpty && !value.contains('/')) {
      return value.trim();
    }
    throw FormatException('Trường $field không hợp lệ.');
  }
}

class _TenantSession {
  const _TenantSession(this.uid, this.userDocumentId);

  final String uid;
  final String userDocumentId;
}
