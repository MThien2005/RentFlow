import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../lifecycle/data/lifecycle_api_data_source.dart';
import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/renter_records.dart';
import '../../domain/repositories/renter_repository.dart';

class FirestoreRenterRepository implements RenterRepository {
  FirestoreRenterRepository(
    this._firestore,
    this._auth,
    this._rooms, {
    LifecycleApiDataSource? lifecycleApi,
  }) : _lifecycleApi = lifecycleApi;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirestoreRoomDataSource _rooms;
  final LifecycleApiDataSource? _lifecycleApi;
  static const _server = GetOptions(source: Source.server);

  @override
  Future<RenterDirectory> getDirectory() async =>
      (await _loadDirectory()).directory;

  /// Builds a read-only Manager directory from only the assigned inventory.
  /// It follows Contracts first, then reads the exact Tenant profiles linked
  /// to those contracts; it never queries or lists the Owner's whole Tenant
  /// collection as a Manager.
  Future<RenterDirectory> getManagerDirectory({
    required String ownerId,
    required RoomInventory inventory,
  }) async =>
      (await _loadManagerDirectory(ownerId: ownerId, inventory: inventory))
          .directory;

  Future<RenterDetail?> getManagerDetail({
    required String ownerId,
    required RoomInventory inventory,
    required String renterId,
  }) async {
    final loaded = await _loadManagerDirectory(
      ownerId: ownerId,
      inventory: inventory,
    );
    return loaded.details
        .where((detail) => detail.profile.id == renterId)
        .firstOrNull;
  }

  Future<_LoadedDirectory> _loadManagerDirectory({
    required String ownerId,
    required RoomInventory inventory,
  }) async {
    final sessionUid = _uid();
    final propertyById = {for (final p in inventory.properties) p.id: p};
    final contractPages = await Future.wait(
      inventory.properties.map((property) {
        if (property.ownerId != ownerId) {
          throw const RenterException(
            'Nhà trọ được phân công không thuộc Owner của hợp đồng.',
          );
        }
        return _firestore
            .collection('Contracts')
            .where('property_id', isEqualTo: property.id)
            .get(_server);
      }),
    );
    _checkSession(sessionUid);
    final contractsByProperty = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{
      for (var i = 0; i < inventory.properties.length; i++)
        inventory.properties[i].id: contractPages[i].docs,
    };

    final contracts = <_ContractData>[];
    final tenantSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    for (final room in inventory.rooms) {
      final property = propertyById[room.propertyId]!;
      for (final document in contractsByProperty[room.propertyId] ?? const []) {
        if (document.data()['room_id'] != room.id) continue;
        final contract = _contract(document, room, property, ownerId);
        contracts.add(contract);
        if (!tenantSnapshots.containsKey(contract.tenantId)) {
          final tenant = await _firestore
              .collection('Tenants')
              .doc(contract.tenantId)
              .get(_server);
          if (!tenant.exists || tenant.data()?['owner_id'] != ownerId) {
            throw const RenterException(
              'Không thể xác minh hồ sơ người thuê trong nhà trọ được giao.',
            );
          }
          tenantSnapshots[contract.tenantId] = tenant;
        }
      }
    }
    _checkSession(sessionUid);

    final tenants = <String, _TenantData>{
      for (final entry in tenantSnapshots.entries)
        entry.key: _tenant(entry.value, ownerId),
    };
    final details = <RenterDetail>[];
    for (final tenant in tenants.values) {
      final tenantContracts = contracts
          .where((contract) => contract.tenantId == tenant.id)
          .toList()..sort((a, b) => b.startDate.compareTo(a.startDate));
      details.add(_detail(tenant, tenantContracts));
    }
    details.sort((a, b) {
      final order = _statusOrder(a.profile.status).compareTo(
        _statusOrder(b.profile.status),
      );
      return order != 0 ? order : a.profile.roomCode.compareTo(b.profile.roomCode);
    });
    return _LoadedDirectory(
      details: details,
      directory: RenterDirectory(
        renters: details.map((detail) => detail.profile).toList(),
        properties: [
          for (final property in inventory.properties)
            RenterPropertyOption(id: property.id, name: property.name),
        ],
        vacantRooms: const [],
      ),
    );
  }

  @override
  Future<RenterDetail?> getDetail(String renterId) async {
    if (renterId.isEmpty || renterId.contains('/')) {
      throw const FormatException('Mã người thuê không hợp lệ.');
    }
    final loaded = await _loadDirectory();
    for (final item in loaded.details) {
      if (item.profile.id == renterId) return item;
    }
    return null;
  }

  @override
  Future<String> addRenter(RenterDraft draft) => Future.error(
    const RenterException(
      'Không thể tạo hồ sơ người thuê riêng. Hãy tạo hợp đồng từ phòng trống.',
    ),
  );

  @override
  Future<void> updateRenter(String renterId, RenterDraft draft) async {
    if (renterId.isEmpty || renterId.contains('/')) {
      throw const FormatException('Mã người thuê không hợp lệ.');
    }
    final uid = _uid();
    final ref = _firestore.collection('Tenants').doc(renterId);
    final phone = draft.phone.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^0\d{9}$').hasMatch(phone)) {
      throw const FormatException(
        'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.',
      );
    }
    final newHash = _phoneHash(phone);
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final data = snapshot.data();
        if (data == null ||
            data['tenant_id'] != renterId ||
            data['owner_id'] != uid) {
          throw const RenterException(
            'Không tìm thấy hồ sơ thuộc nhà trọ của bạn.',
          );
        }

        final currentPhone = data['phone_number'];
        final currentHash = data['phone_index_hash'];
        if (currentPhone is! String || currentPhone.isEmpty) {
          throw const RenterException(
            'Không thể xác minh chỉ mục số điện thoại hiện tại.',
          );
        }
        final phoneChanged = currentPhone != phone;
        DocumentReference<Map<String, dynamic>>? oldIndexRef;
        DocumentReference<Map<String, dynamic>>? newIndexRef;
        if (phoneChanged) {
          if (currentHash is! String ||
              currentHash != _phoneHash(currentPhone)) {
            throw const RenterException(
              'Không thể đổi số điện thoại an toàn vì chỉ mục hiện tại không khớp.',
            );
          }
          oldIndexRef = _phoneIndex(uid, currentHash);
          newIndexRef = _phoneIndex(uid, newHash);
          final oldIndex = await transaction.get(oldIndexRef);
          final newIndex = await transaction.get(newIndexRef);
          if (!oldIndex.exists || oldIndex.data()?['tenant_id'] != renterId) {
            throw const RenterException(
              'Không thể đổi số điện thoại vì thiếu chỉ mục hiện tại.',
            );
          }
          if (newIndex.exists) {
            throw const RenterException(
              'Số điện thoại này đã được sử dụng bởi hồ sơ khác.',
            );
          }
        }

        final rawIdentity = data['identity_info'];
        if (rawIdentity != null && rawIdentity is! Map<String, dynamic>) {
          throw const FormatException('Thông tin định danh không hợp lệ.');
        }
        final identity = Map<String, dynamic>.from(
          (rawIdentity as Map<String, dynamic>?) ?? const {},
        );
        _setOrRemove(
          identity,
          'date_of_birth',
          draft.birthDate == null ? null : Timestamp.fromDate(draft.birthDate!),
        );
        _setOrRemove(identity, 'gender', draft.gender?.name.toUpperCase());
        _setOrRemove(identity, 'cccd', _trimmedOrNull(draft.nationalId));
        _setOrRemove(identity, 'hometown', _trimmedOrNull(draft.hometown));

        transaction.update(ref, {
          'full_name': draft.fullName.trim(),
          'phone_number': phone,
          'email': draft.email.trim(),
          'identity_info': identity,
          'updated_at': FieldValue.serverTimestamp(),
          if (phoneChanged) 'phone_index_hash': newHash,
        });
        if (phoneChanged) {
          transaction.set(newIndexRef!, {
            'tenant_id': renterId,
            'created_at': FieldValue.serverTimestamp(),
          });
          transaction.delete(oldIndexRef!);
        }
      });
      _checkSession(uid);
    } on RenterException {
      rethrow;
    } on FirebaseException catch (error) {
      throw RenterException(
        'Không thể cập nhật hồ sơ người thuê (${error.code}).',
      );
    }
  }

  @override
  Future<String> removeOrArchiveRenter(String renterId) async {
    if (renterId.isEmpty || renterId.contains('/')) {
      throw const FormatException('Mã người thuê không hợp lệ.');
    }
    final uid = _uid();
    final api = _lifecycleApi;
    if (api == null) {
      throw const RenterException(
        'Chưa cấu hình Backend để bảo vệ thao tác hồ sơ người thuê.',
      );
    }
    try {
      final action = await api.removeOrArchiveTenant(renterId);
      _checkSession(uid);
      return action;
    } on LifecycleApiException catch (error) {
      throw RenterException(error.message);
    }
  }

  Future<_LoadedDirectory> _loadDirectory() async {
    final uid = _uid();
    final inventory = await _rooms.getInventory();
    _checkSession(uid);
    final tenantSnapshot = await _firestore
        .collection('Tenants')
        .where('owner_id', isEqualTo: uid)
        .get(_server);
    _checkSession(uid);
    final contractSnapshots = await Future.wait(
      inventory.rooms.map(
        (room) => _firestore
            .collection('Contracts')
            .where('room_id', isEqualTo: room.id)
            .get(_server),
      ),
    );
    _checkSession(uid);

    final tenants = <String, _TenantData>{
      for (final document in tenantSnapshot.docs)
        document.id: _tenant(document, uid),
    };
    final contracts = <_ContractData>[];
    for (var index = 0; index < contractSnapshots.length; index++) {
      final room = inventory.rooms[index];
      final property = inventory.properties
          .where((item) => item.id == room.propertyId)
          .firstOrNull;
      if (property == null) {
        throw const FormatException('Không tìm thấy nhà trọ của phòng.');
      }
      for (final document in contractSnapshots[index].docs) {
        final contract = _contract(document, room, property, uid);
        if (!tenants.containsKey(contract.tenantId)) {
          throw const FormatException(
            'Hợp đồng đang tham chiếu hồ sơ người thuê không thuộc Owner.',
          );
        }
        contracts.add(contract);
      }
    }

    final details = <RenterDetail>[];
    for (final tenant in tenants.values) {
      final tenantContracts =
          contracts.where((item) => item.tenantId == tenant.id).toList()
            ..sort((a, b) => b.startDate.compareTo(a.startDate));
      details.add(_detail(tenant, tenantContracts));
    }
    details.sort((a, b) {
      final statusOrder = _statusOrder(
        a.profile.status,
      ).compareTo(_statusOrder(b.profile.status));
      return statusOrder != 0
          ? statusOrder
          : a.profile.roomCode.compareTo(b.profile.roomCode);
    });

    return _LoadedDirectory(
      details: details,
      directory: RenterDirectory(
        renters: details.map((item) => item.profile).toList(),
        properties: [
          for (final property in inventory.properties)
            RenterPropertyOption(id: property.id, name: property.name),
        ],
        vacantRooms: [
          for (final room in inventory.rooms)
            if (room.status == RoomStatus.vacant)
              RenterRoomOption(
                roomId: room.id,
                label:
                    '${room.code} · ${inventory.properties.where((p) => p.id == room.propertyId).firstOrNull?.name ?? ''}',
                rentVnd: room.rentVnd,
              ),
        ],
      ),
    );
  }

  _TenantData _tenant(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
  ) {
    final data = document.data();
    final profileStatus = data?['profile_status'];
    if (data == null ||
        data['tenant_id'] != document.id ||
        data['owner_id'] != uid ||
        (profileStatus != null &&
            profileStatus != 'ACTIVE' &&
            profileStatus != 'ARCHIVED') ||
        data['full_name'] is! String ||
        data['phone_number'] is! String ||
        (data['email'] != null && data['email'] is! String)) {
      throw const FormatException('Hồ sơ người thuê không hợp lệ.');
    }
    final rawIdentity = data['identity_info'];
    if (rawIdentity != null && rawIdentity is! Map<String, dynamic>) {
      throw const FormatException('Thông tin định danh không hợp lệ.');
    }
    final identity = (rawIdentity as Map<String, dynamic>?) ?? const {};
    final rawDate = identity['date_of_birth'];
    final rawGender = identity['gender'];
    final rawCccd = identity['cccd'];
    final rawHometown = identity['hometown'];
    if ((rawDate != null && rawDate is! Timestamp) ||
        (rawGender != null && rawGender is! String) ||
        (rawCccd != null && rawCccd is! String) ||
        (rawHometown != null && rawHometown is! String)) {
      throw const FormatException('Thông tin cá nhân không hợp lệ.');
    }
    return _TenantData(
      id: document.id,
      fullName: data['full_name'] as String,
      phone: data['phone_number'] as String,
      email: data['email'] as String? ?? '',
      birthDate: (rawDate as Timestamp?)?.toDate(),
      gender: _gender(rawGender as String?),
      nationalId: rawCccd as String? ?? '',
      hometown: rawHometown as String? ?? '',
      isArchived: profileStatus == 'ARCHIVED',
    );
  }

  _ContractData _contract(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
    RoomRecord room,
    PropertyRecord property,
    String uid,
  ) {
    final data = document.data();
    if (data['owner_id'] != uid ||
        data['room_id'] != room.id ||
        data['property_id'] != property.id ||
        data['tenant_id'] is! String ||
        data['start_date'] is! Timestamp ||
        data['move_in_date'] is! Timestamp ||
        data['end_date'] is! Timestamp ||
        data['signed_at'] is! Timestamp ||
        data['monthly_rent'] is! int ||
        data['deposit_amount'] is! int ||
        !['ACTIVE', 'ENDED'].contains(data['contract_status'])) {
      throw const FormatException('Dữ liệu hợp đồng người thuê không hợp lệ.');
    }
    final status = data['contract_status'] as String;
    final startDate = (data['start_date'] as Timestamp).toDate();
    final endDate = (data['end_date'] as Timestamp).toDate();
    return _ContractData(
      id: document.id,
      tenantId: data['tenant_id'] as String,
      roomId: room.id,
      roomCode: room.code,
      propertyId: property.id,
      propertyName: property.name,
      state: status == 'ACTIVE' && endDate.isAfter(DateTime.now())
          ? RenterContractState.active
          : RenterContractState.ended,
      signedAt: (data['signed_at'] as Timestamp).toDate(),
      startDate: startDate,
      moveInDate: (data['move_in_date'] as Timestamp).toDate(),
      endDate: endDate,
      monthlyRentVnd: data['monthly_rent'] as int,
      depositVnd: data['deposit_amount'] as int,
    );
  }

  RenterDetail _detail(_TenantData tenant, List<_ContractData> contracts) {
    final current = contracts
        .where((item) => item.state == RenterContractState.active)
        .firstOrNull;
    final selected = current ?? contracts.firstOrNull;
    final status = selected == null
        ? RenterStatus.unknown
        : selected.state == RenterContractState.ended
        ? RenterStatus.left
        : selected.endDate.difference(DateTime.now()).inDays <= 45
        ? RenterStatus.expiring
        : RenterStatus.renting;
    final profile = RenterProfile(
      id: tenant.id,
      fullName: tenant.fullName,
      phone: tenant.phone,
      email: tenant.email,
      birthDate: tenant.birthDate,
      gender: tenant.gender,
      nationalId: tenant.nationalId,
      hometown: tenant.hometown,
      status: tenant.isArchived ? RenterStatus.archived : status,
      roomId: selected?.roomId ?? '',
      roomCode: selected?.roomCode ?? '',
      propertyId: selected?.propertyId ?? '',
      propertyName: selected?.propertyName ?? '',
      moveInDate: selected?.moveInDate,
      roomCodes: contracts.map((item) => item.roomCode).toSet().toList(),
      propertyIds: contracts.map((item) => item.propertyId).toSet().toList(),
      contract: selected == null
          ? null
          : RenterContract(
              id: selected.id,
              state: selected.state,
              signedAt: selected.signedAt,
              startDate: selected.startDate,
              endDate: selected.endDate,
              monthlyRentVnd: selected.monthlyRentVnd,
              depositVnd: selected.depositVnd,
            ),
    );
    final history = <RenterHistoryEntry>[
      for (final item in contracts) ...[
        RenterHistoryEntry(
          date: item.signedAt,
          title: 'Ký hợp đồng ${item.id}',
          description: 'Phòng ${item.roomCode} · ${item.propertyName}',
          kind: RenterHistoryKind.contract,
        ),
        RenterHistoryEntry(
          date: item.moveInDate,
          title: 'Nhận phòng',
          description: 'Bắt đầu thuê phòng ${item.roomCode}',
          kind: RenterHistoryKind.moveIn,
        ),
        if (item.state == RenterContractState.ended)
          RenterHistoryEntry(
            date: item.endDate,
            title: 'Trả phòng',
            description: 'Kết thúc hợp đồng ${item.id}',
            kind: RenterHistoryKind.moveOut,
          ),
      ],
    ]..sort((a, b) => b.date.compareTo(a.date));
    return RenterDetail(profile: profile, invoices: const [], history: history);
  }

  RenterGender? _gender(String? value) => switch (value?.toUpperCase()) {
    'MALE' || 'NAM' => RenterGender.male,
    'FEMALE' || 'NỮ' => RenterGender.female,
    null || '' => null,
    _ => throw const FormatException('Giới tính trong hồ sơ không hợp lệ.'),
  };

  DocumentReference<Map<String, dynamic>> _phoneIndex(
    String uid,
    String hash,
  ) => _firestore
      .collection('OwnerTenantPhoneIndexes')
      .doc(uid)
      .collection('phones')
      .doc(hash);

  String _phoneHash(String phone) =>
      sha256.convert(utf8.encode(phone)).toString();

  String? _trimmedOrNull(String value) =>
      value.trim().isEmpty ? null : value.trim();

  void _setOrRemove(Map<String, dynamic> map, String key, Object? value) {
    if (value == null) {
      map.remove(key);
    } else {
      map[key] = value;
    }
  }

  int _statusOrder(RenterStatus status) => switch (status) {
    RenterStatus.renting => 0,
    RenterStatus.expiring => 1,
    RenterStatus.unknown => 2,
    RenterStatus.left => 3,
    RenterStatus.archived => 4,
  };

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
    }
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.');
    }
  }
}

class _TenantData {
  const _TenantData({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.birthDate,
    required this.gender,
    required this.nationalId,
    required this.hometown,
    required this.isArchived,
  });

  final String id;
  final String fullName;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final RenterGender? gender;
  final String nationalId;
  final String hometown;
  final bool isArchived;
}

class _ContractData {
  const _ContractData({
    required this.id,
    required this.tenantId,
    required this.roomId,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    required this.state,
    required this.signedAt,
    required this.startDate,
    required this.moveInDate,
    required this.endDate,
    required this.monthlyRentVnd,
    required this.depositVnd,
  });

  final String id;
  final String tenantId;
  final String roomId;
  final String roomCode;
  final String propertyId;
  final String propertyName;
  final RenterContractState state;
  final DateTime signedAt;
  final DateTime startDate;
  final DateTime moveInDate;
  final DateTime endDate;
  final int monthlyRentVnd;
  final int depositVnd;
}

class _LoadedDirectory {
  const _LoadedDirectory({required this.directory, required this.details});

  final RenterDirectory directory;
  final List<RenterDetail> details;
}
