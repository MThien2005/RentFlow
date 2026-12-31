import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/auth/operation_context.dart';
import '../../domain/entities/room_records.dart';
import '../../domain/entities/room_utility_billing_config.dart';
import 'room_contract_rent_api_data_source.dart';
import '../models/room_utility_billing_config_model.dart';

class FirestoreRoomDataSource {
  FirestoreRoomDataSource(
    this._firestore,
    this._auth, {
    OperationContext? operationContext,
    RoomContractRentApiDataSource? contractRentApi,
  }) : _operationContext = operationContext,
       _contractRentApi = contractRentApi;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final OperationContext? _operationContext;
  final RoomContractRentApiDataSource? _contractRentApi;
  bool get _isManager => _operationContext?.role == OperationRole.manager;
  String get _ownerId => _operationContext?.ownerUid ?? _uid();
  static const _server = GetOptions(source: Source.server);
  static const _contractRoomLocks = bool.fromEnvironment(
    'CONTRACT_ROOM_LOCKS',
    defaultValue: true,
  );

  Future<T> _roomOperation<T>(
    String operation,
    Future<T> Function() run,
  ) async {
    try {
      return await run();
    } on FirebaseException catch (error) {
      throw FirebaseException(
        plugin: error.plugin,
        code: error.code,
        message: '$operation: ${error.message ?? error.code}',
      );
    }
  }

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

  Future<void> _checkPropertyOwner(String propertyId, String uid) async {
    if (_isManager) _operationContext!.require(propertyId, 'utilityReadings');
    final snapshot = await _firestore
        .collection('Properties')
        .doc(propertyId)
        .get(_server);
    _checkSession(uid);
    if (!snapshot.exists || snapshot.data()?['owner_id'] != _ownerId) {
      throw StateError('Không tìm thấy nhà trọ thuộc tài khoản hiện tại.');
    }
  }

  Future<RoomInventory> getProperties() async {
    final uid = _uid();
    final snapshot = await _firestore
        .collection('Properties')
        .where('owner_id', isEqualTo: uid)
        .get(_server);
    _checkSession(uid);
    return RoomInventory(
      properties: snapshot.docs.map(_property).toList(),
      rooms: const [],
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  Future<RoomInventory> getInventory() async {
    final uid = _uid();
    final properties = await _firestore
        .collection('Properties')
        .where('owner_id', isEqualTo: uid)
        .get(_server);
    final propertyRecords = properties.docs.map(_property).toList();
    final roomSnapshots = await Future.wait(
      propertyRecords.map(
        (property) => _firestore
            .collection('Rooms')
            .where('property_id', isEqualTo: property.id)
            .get(_server),
      ),
    );
    final rooms = roomSnapshots
        .expand((snapshot) => snapshot.docs.map(_room))
        .toList();
    final roomsWithContractRent = await _attachActiveContractRent(
      uid: uid,
      properties: propertyRecords,
      rooms: rooms,
    );
    _checkSession(uid);
    return RoomInventory(
      properties: propertyRecords,
      rooms: roomsWithContractRent,
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  /// Reads only the properties recorded on a verified Manager assignment.
  /// The caller's supplied IDs do not grant access by themselves; Firestore
  /// Rules must prove each ManagerAssignments/{uid}/properties/{id} link.
  Future<RoomInventory> getInventoryForProperties(
    Set<String> propertyIds,
  ) async {
    final uid = _uid();
    if (propertyIds.isEmpty || propertyIds.length > 100) {
      throw const FormatException('Phân công nhà trọ không hợp lệ.');
    }
    final propertySnapshots = await Future.wait(
      propertyIds.map(
        (id) => _firestore.collection('Properties').doc(id).get(_server),
      ),
    );
    final properties = [
      for (final snapshot in propertySnapshots)
        if (snapshot.exists) _property(snapshot),
    ];
    final roomSnapshots = await Future.wait(
      properties.map(
        (property) => _firestore
            .collection('Rooms')
            .where('property_id', isEqualTo: property.id)
            .get(_server),
      ),
    );
    final rooms = roomSnapshots
        .expand((snapshot) => snapshot.docs.map(_room))
        .toList(growable: false);
    final roomsWithContractRent = await _attachActiveContractRent(
      uid: uid,
      properties: properties,
      rooms: rooms,
    );
    _checkSession(uid);
    return RoomInventory(
      properties: properties,
      rooms: roomsWithContractRent,
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  Future<List<RoomRecord>> _attachActiveContractRent({
    required String uid,
    required List<PropertyRecord> properties,
    required List<RoomRecord> rooms,
  }) async {
    if (rooms.isEmpty || properties.isEmpty || _contractRentApi == null) {
      return rooms;
    }
    final contractReadableProperties = properties
        .where(
          (property) =>
              !_isManager ||
              _operationContext!.canOperateOn(property.id, 'contracts'),
        )
        .toList(growable: false);
    if (contractReadableProperties.isEmpty) return rooms;
    final verifiedRent = <String, int>{};
    for (final property in contractReadableProperties) {
      if (property.status != PropertyStatus.active) continue;
      try {
        verifiedRent.addAll(
          await _contractRentApi.getActiveRoomRents(property.id),
        );
      } on RoomContractRentApiException {
        // Keep the room inventory available while refusing to substitute the
        // listing price for a price that the Backend could not verify.
      }
      _checkSession(uid);
    }
    return rooms
        .map(
          (room) => room.copyWith(activeContractRentVnd: verifiedRent[room.id]),
        )
        .toList(growable: false);
  }

  Future<RoomDetail?> getManagerRoomDetail(
    String roomId,
    Set<String> propertyIds, {
    required bool includeContracts,
    required bool includeTenants,
  }) async {
    final inventory = await getInventoryForProperties(propertyIds);
    final base = inventory.detailFor(roomId);
    if (base == null) return null;
    if (!includeContracts) return base;
    final uid = _uid();
    final matches = await _firestore
        .collection('Contracts')
        .where('property_id', isEqualTo: base.property.id)
        .where('room_id', isEqualTo: roomId)
        .get(_server);
    _checkSession(uid);
    if (matches.docs.length > 1) {
      throw const FormatException(
        'Phòng có nhiều hồ sơ hợp đồng không nhất quán.',
      );
    }
    if (matches.docs.isEmpty) return base;
    final contractDoc = matches.docs.single;
    final contractData = contractDoc.data();
    final start = contractData['start_date'];
    final end = contractData['end_date'];
    final tenantId = contractData['tenant_id'];
    if (contractData['owner_id'] != base.property.ownerId ||
        contractData['contract_status'] is! String ||
        start is! Timestamp ||
        end is! Timestamp ||
        tenantId is! String ||
        tenantId.isEmpty ||
        tenantId.contains('/') ||
        contractData['monthly_rent'] is! int ||
        contractData['deposit_amount'] is! int) {
      throw const FormatException('Dữ liệu hợp đồng không hợp lệ.');
    }
    TenantRecord? tenant;
    if (includeTenants) {
      final tenantDoc = await _firestore
          .collection('Tenants')
          .doc(tenantId)
          .get(_server);
      _checkSession(uid);
      final tenantData = tenantDoc.data();
      if (tenantData != null &&
          tenantData['tenant_id'] == tenantId &&
          tenantData['owner_id'] == base.property.ownerId &&
          tenantData['full_name'] is String) {
        tenant = TenantRecord(
          id: tenantId,
          fullName: tenantData['full_name'] as String,
          phone: tenantData['phone_number'] as String? ?? '',
          email: tenantData['email'] as String?,
          roomId: roomId,
          userDocumentId: tenantData['user_id'] as String?,
          linkState: tenantData['link_status'] == 'LINKED'
              ? TenantLinkState.linked
              : TenantLinkState.unknown,
        );
      }
    }
    final contract = ContractRecord(
      id: contractDoc.id,
      roomId: roomId,
      tenantId: tenantId,
      startDate: start.toDate(),
      endDate: end.toDate(),
      depositVnd: contractData['deposit_amount'] as int,
      monthlyRentVnd: contractData['monthly_rent'] as int,
      occupantCount: contractData['occupant_count'] as int?,
    );
    return RoomDetail(
      room: base.room,
      property: base.property,
      tenant: tenant,
      contract: contract,
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: true,
      tenancyDataAvailable: true,
    );
  }

  Future<RoomDetail> loadTenancy(RoomDetail detail) async {
    final uid = _uid();
    if (detail.property.ownerId != uid ||
        detail.room.propertyId != detail.property.id) {
      throw StateError('Phòng không thuộc tài khoản hiện tại.');
    }
    final lock = await _roomOperation(
      'Đọc khóa hợp đồng',
      () => _firestore
          .collection('ContractRoomLocks')
          .doc(detail.room.id)
          .get(_server),
    );
    _checkSession(uid);
    final lockData = lock.data();
    if (lockData == null ||
        lockData['owner_id'] != uid ||
        lockData['property_id'] != detail.property.id ||
        lockData['room_id'] != detail.room.id) {
      return detail.withTenancy(inconsistent: true);
    }
    final contractId = lockData['contract_id'];
    if (contractId == null) {
      return detail.withTenancy(
        inconsistent: detail.room.status == RoomStatus.occupied,
      );
    }
    if (contractId is! String ||
        contractId.isEmpty ||
        contractId.contains('/')) {
      return detail.withTenancy(inconsistent: true);
    }
    final contract = await _roomOperation(
      'Đọc hợp đồng của phòng',
      () => _firestore.collection('Contracts').doc(contractId).get(_server),
    );
    _checkSession(uid);
    final data = contract.data();
    if (data == null ||
        data['owner_id'] != uid ||
        data['property_id'] != detail.property.id ||
        data['room_id'] != detail.room.id ||
        data['tenant_id'] is! String ||
        data['tenant_id'] != data['representative_tenant_id'] ||
        data['start_date'] is! Timestamp ||
        data['end_date'] is! Timestamp ||
        data['monthly_rent'] is! int ||
        data['deposit_amount'] is! int ||
        !['ACTIVE', 'ENDED'].contains(data['contract_status'])) {
      return detail.withTenancy(inconsistent: true);
    }
    final tenantId = data['tenant_id'] as String;
    if (tenantId.isEmpty || tenantId.contains('/')) {
      return detail.withTenancy(inconsistent: true);
    }
    final start = (data['start_date'] as Timestamp).toDate();
    final end = (data['end_date'] as Timestamp).toDate();
    final now = DateTime.now();
    if (data['contract_status'] == 'ENDED' || !end.isAfter(now)) {
      return detail.withTenancy(
        inconsistent: detail.room.status == RoomStatus.occupied,
      );
    }
    if (start.isAfter(now) || detail.room.status != RoomStatus.occupied) {
      return detail.withTenancy(inconsistent: true);
    }
    final tenant = await _roomOperation(
      'Đọc hồ sơ người thuê',
      () => _firestore.collection('Tenants').doc(tenantId).get(_server),
    );
    _checkSession(uid);
    final tenantData = tenant.data();
    if (tenantData == null ||
        tenantData['tenant_id'] != tenantId ||
        tenantData['owner_id'] != uid ||
        tenantData['full_name'] is! String ||
        tenantData['phone_number'] is! String ||
        (tenantData['email'] != null && tenantData['email'] is! String)) {
      return detail.withTenancy(inconsistent: true);
    }
    final linked = tenantData['link_status'] == 'LINKED';
    if (linked !=
        (tenantData['user_id'] is String &&
            (tenantData['user_id'] as String).isNotEmpty)) {
      return detail.withTenancy(inconsistent: true);
    }
    var linkState = linked ? TenantLinkState.linked : TenantLinkState.unknown;
    if (!linked) {
      final invitations = await _roomOperation(
        'Đọc yêu cầu liên kết',
        () => _firestore
            .collection('TenantLinkInvitations')
            .where('owner_id', isEqualTo: uid)
            .get(_server),
      );
      _checkSession(uid);
      for (final invite in invitations.docs) {
        final invitation = invite.data();
        if (invitation['tenant_id'] != tenantId ||
            invitation['status'] != 'CLAIMED') {
          continue;
        }
        final expires = invitation['expires_at'];
        final requestedBy = invitation['requested_by'];
        if (expires is! Timestamp ||
            requestedBy is! String ||
            requestedBy.isEmpty ||
            requestedBy.contains('/')) {
          throw const FormatException('Yêu cầu liên kết không hợp lệ.');
        }
        if (!expires.toDate().isAfter(now)) continue;
        final request = await _roomOperation(
          'Đọc trạng thái yêu cầu liên kết',
          () => invite.reference
              .collection('requests')
              .doc(requestedBy)
              .get(_server),
        );
        _checkSession(uid);
        if (request.data()?['status'] == 'PENDING' &&
            request.data()?['firebase_uid'] == requestedBy) {
          linkState = TenantLinkState.pending;
          break;
        }
      }
    }
    final currentLock = await _roomOperation(
      'Kiểm tra lại khóa hợp đồng',
      () => lock.reference.get(_server),
    );
    _checkSession(uid);
    if (currentLock.data()?['contract_id'] != contractId ||
        currentLock.data()?['updated_at'] != lockData['updated_at']) {
      throw StateError('Hợp đồng của phòng đã thay đổi. Vui lòng thử lại.');
    }
    return detail.withTenancy(
      tenant: TenantRecord(
        id: tenantId,
        fullName: tenantData['full_name'] as String,
        phone: tenantData['phone_number'] as String,
        roomId: detail.room.id,
        email: tenantData['email'] as String?,
        linkState: linkState,
        userDocumentId: tenantData['user_id'] as String?,
      ),
      contract: ContractRecord(
        id: contractId,
        roomId: detail.room.id,
        tenantId: tenantId,
        startDate: start,
        endDate: end,
        depositVnd: data['deposit_amount'] as int,
        monthlyRentVnd: data['monthly_rent'] as int,
      ),
    );
  }

  Future<RoomDetail> loadUtilityReadings(RoomDetail detail) async {
    final uid = _uid();
    if ((_isManager
            ? !_operationContext!.canOperateOn(
                detail.property.id,
                'utilityReadings',
              )
            : detail.property.ownerId != uid) ||
        detail.property.ownerId != _ownerId ||
        detail.room.propertyId != detail.property.id) {
      throw StateError('Phòng không thuộc tài khoản hiện tại.');
    }
    final readings = await _loadUtilityReadingsForRoom(
      roomId: detail.room.id,
      propertyId: detail.property.id,
      uid: uid,
    );
    return detail.withUtilityReadings(readings);
  }

  Future<List<UtilityReadingRecord>> _loadUtilityReadingsForRoom({
    required String roomId,
    required String propertyId,
    required String uid,
  }) async {
    final snapshot = await _roomOperation(
      'Đọc chỉ số điện nước',
      () => _firestore
          .collection('UtilityReadings')
          .where('room_id', isEqualTo: roomId)
          .where('property_id', isEqualTo: propertyId)
          .get(_server),
    );
    _checkSession(uid);

    final periods = <String, Map<String, _UtilityMeterSnapshot>>{};
    for (final document in snapshot.docs) {
      final data = document.data();
      if (data['room_id'] != roomId || data['property_id'] != propertyId) {
        throw const FormatException('Chỉ số không khớp phòng và nhà trọ.');
      }
      if (data['reading_status'] != 'CONFIRMED') continue;
      final period = data['billing_period'];
      final periodMatch = period is String
          ? RegExp(r'^(0[1-9]|1[0-2])/((?:19|20)[0-9]{2})$').firstMatch(period)
          : null;
      final type = data['utility_type'];
      final previous = data['previous_reading'];
      final current = data['current_reading'];
      final expectedUnit = switch (type) {
        'ELECTRICITY' => 'kWh',
        'WATER' => 'm³',
        _ => null,
      };
      final unit = data['unit'];
      final month = periodMatch?.group(1);
      final year = periodMatch?.group(2);
      final periodStart = data['period_start'];
      final recordedAt = data['recorded_at'] ?? data['confirmed_at'];
      if (periodMatch == null ||
          expectedUnit == null ||
          (unit != null && unit != expectedUnit) ||
          previous is! int ||
          current is! int ||
          previous < 0 ||
          current < previous ||
          (data['period_month'] != null && data['period_month'] != month) ||
          (data['period_year'] != null && data['period_year'] != year) ||
          (periodStart != null && periodStart is! Timestamp) ||
          (recordedAt != null && recordedAt is! Timestamp)) {
        throw const FormatException('Dữ liệu chỉ số điện nước không hợp lệ.');
      }
      final start = periodStart is Timestamp
          ? periodStart.toDate()
          : DateTime.utc(int.parse(year!), int.parse(month!));
      final recorded = recordedAt is Timestamp ? recordedAt.toDate() : start;
      final values = periods.putIfAbsent(period as String, () => {});
      if (values.containsKey(type)) {
        throw StateError('Kỳ $period có chỉ số $expectedUnit bị trùng.');
      }
      values[type as String] = _UtilityMeterSnapshot(
        id: document.id,
        type: type,
        previous: previous,
        current: current,
        previousId: data['previous_reading_id'] as String?,
        periodStart: start,
        recordedAt: recorded,
        recordedBy: data['recorded_by'] as String?,
        note: data['note'] as String? ?? '',
      );
    }

    final records = <UtilityReadingRecord>[];
    for (final entry in periods.entries) {
      final meters = entry.value;
      final electricity = meters['ELECTRICITY'];
      final water = meters['WATER'];
      final representative = electricity ?? water!;
      final match = RegExp(
        r'^(0[1-9]|1[0-2])/(19|20)[0-9]{2}$',
      ).firstMatch(entry.key)!;
      final month = match.group(1)!;
      final year = match.group(2)!;
      records.add(
        UtilityReadingRecord(
          id: '${roomId}_$year$month',
          roomId: roomId,
          propertyId: propertyId,
          billingPeriod: entry.key,
          periodStart: representative.periodStart,
          recordedAt: representative.recordedAt,
          electricityKwh: electricity?.current,
          waterM3: water?.current,
          electricityPreviousReading: electricity?.previous,
          waterPreviousReading: water?.previous,
          electricityReadingId: electricity?.id,
          waterReadingId: water?.id,
          electricityPreviousReadingId: electricity?.previousId,
          waterPreviousReadingId: water?.previousId,
          recordedBy: electricity?.recordedBy ?? water?.recordedBy,
          electricityConfirmed: electricity != null,
          waterConfirmed: water != null,
          note: electricity?.note.isNotEmpty == true
              ? electricity!.note
              : water?.note ?? '',
        ),
      );
    }
    records.sort(
      (left, right) =>
          right.effectivePeriodStart.compareTo(left.effectivePeriodStart),
    );
    return List.unmodifiable(records);
  }

  Future<void> _adjustConfirmedUtilityReading({
    required String uid,
    required String ownerId,
    required String roomId,
    required String propertyId,
    required String utilityType,
    required String unit,
    required String billingPeriod,
    required String readingId,
    required int previousReading,
    required int currentReading,
    required String reason,
  }) async {
    final readingRef = _firestore.collection('UtilityReadings').doc(readingId);
    final roomRef = _firestore.collection('Rooms').doc(roomId);
    final propertyRef = _firestore.collection('Properties').doc(propertyId);
    final lockRef = _firestore
        .collection('UtilityReadingLocks')
        .doc('${roomId}_$utilityType');
    final adjustments = _firestore.collection('UtilityReadingAdjustments');

    await _roomOperation('Điều chỉnh chỉ số đã xác nhận', () async {
      await _firestore.runTransaction((transaction) async {
        final refs = [roomRef, propertyRef, readingRef, lockRef];
        final snapshots = await Future.wait(
          refs.map((reference) => transaction.get(reference)),
        );
        final room = snapshots[0];
        final property = snapshots[1];
        final reading = snapshots[2];
        final lock = snapshots[3];
        final old = reading.data();
        if (!room.exists ||
            room.data()?['property_id'] != propertyId ||
            !property.exists ||
            property.data()?['owner_id'] != ownerId ||
            (_isManager &&
                !_operationContext!.canOperateOn(
                  propertyId,
                  'utilityReadings',
                ))) {
          throw StateError('Phòng không còn thuộc nhà trọ được phân công.');
        }
        if (!reading.exists ||
            old?['reading_status'] != 'CONFIRMED' ||
            old?['room_id'] != roomId ||
            old?['property_id'] != propertyId ||
            old?['utility_type'] != utilityType ||
            old?['unit'] != unit ||
            old?['billing_period'] != billingPeriod ||
            lock.data()?['current_reading_id'] != readingId) {
          throw StateError(
            'Chỉ số không còn là kỳ mới nhất. Tải lại dữ liệu trước khi sửa.',
          );
        }
        final oldPrevious = old?['previous_reading'];
        final oldCurrent = old?['current_reading'];
        if (oldPrevious is! int || oldCurrent is! int) {
          throw const FormatException('Dữ liệu chỉ số hiện tại không hợp lệ.');
        }
        if (oldPrevious == previousReading && oldCurrent == currentReading) {
          return;
        }
        if (previousReading < 0 || currentReading < previousReading) {
          throw const FormatException(
            'Chỉ số kỳ này không được nhỏ hơn chỉ số kỳ trước.',
          );
        }
        final previousReadingId = old?['previous_reading_id'];
        if (previousReadingId is String && previousReadingId.isNotEmpty) {
          final previousSnapshot = await transaction.get(
            _firestore.collection('UtilityReadings').doc(previousReadingId),
          );
          final previousData = previousSnapshot.data();
          if (!previousSnapshot.exists ||
              previousData?['reading_status'] != 'CONFIRMED' ||
              previousData?['room_id'] != roomId ||
              previousData?['property_id'] != propertyId ||
              previousData?['utility_type'] != utilityType ||
              previousData?['current_reading'] != previousReading) {
            throw StateError(
              'Chỉ số đầu kỳ phải khớp với số cuối kỳ đã xác nhận trước đó. Hãy kiểm tra tính liên tục giữa các kỳ.',
            );
          }
        }
        final revision = old?['adjustment_revision'] is int
            ? old!['adjustment_revision'] as int
            : 0;
        final nextRevision = revision + 1;
        final adjustmentId =
            '${readingId}_edit_${nextRevision.toString().padLeft(6, '0')}';
        final adjustmentRef = adjustments.doc(adjustmentId);
        transaction.update(readingRef, {
          'previous_reading': previousReading,
          'current_reading': currentReading,
          'adjustment_revision': nextRevision,
          'last_adjustment_id': adjustmentId,
        });
        transaction.set(adjustmentRef, {
          'adjustment_id': adjustmentId,
          'target_reading_id': readingId,
          'room_id': roomId,
          'property_id': propertyId,
          'utility_type': utilityType,
          'billing_period': billingPeriod,
          'source_reading_id': old?['previous_reading_id'],
          'original_previous_reading': oldPrevious,
          'adjusted_previous_reading': previousReading,
          'original_current_reading': oldCurrent,
          'adjusted_current_reading': currentReading,
          'reason': reason,
          'created_by': uid,
          'created_at': FieldValue.serverTimestamp(),
        });
      });
    });
    _checkSession(uid);
  }

  Future<UtilityReadingRecord> addUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
    DateTime? periodStart,
    bool recordElectricity = true,
    bool recordWater = true,
  }) async {
    if (!recordElectricity && !recordWater) {
      throw const FormatException('Không có công tơ nào cần ghi trong kỳ.');
    }
    if ((recordElectricity && electricityKwh < 0) ||
        (recordWater && waterM3 < 0)) {
      throw const FormatException('Chỉ số không được âm.');
    }
    if (note.trim().length > 500) {
      throw const FormatException('Ghi chú tối đa 500 ký tự.');
    }
    final uid = _uid();
    final ownerId = _ownerId;
    final roomRef = _firestore.collection('Rooms').doc(roomId);
    final roomSnapshot = await _roomOperation(
      'Đọc phòng trước khi ghi chỉ số',
      () => roomRef.get(_server),
    );
    _checkSession(uid);
    final roomData = roomSnapshot.data();
    final propertyId = roomData?['property_id'];
    if (!roomSnapshot.exists || propertyId is! String || propertyId.isEmpty) {
      throw StateError('Không tìm thấy phòng cần ghi chỉ số.');
    }
    await _roomOperation(
      'Kiểm tra quyền sở hữu nhà trọ',
      () => _checkPropertyOwner(propertyId, uid),
    );

    final readings = await _loadUtilityReadingsForRoom(
      roomId: roomId,
      propertyId: propertyId,
      uid: uid,
    );
    final now = DateTime.now();
    final selectedPeriod = DateTime.utc(
      (periodStart ?? now).year,
      (periodStart ?? now).month,
    );
    final billingMonth = selectedPeriod.month.toString().padLeft(2, '0');
    final billingYear = selectedPeriod.year.toString();
    final billingPeriod = '$billingMonth/$billingYear';
    final periodKey = '$billingYear$billingMonth';

    final existingPeriodReading = readings
        .where((reading) => reading.billingPeriod == billingPeriod)
        .firstOrNull;
    if (existingPeriodReading != null) {
      Future<void> adjustIfChanged({
        required bool requested,
        required String utilityType,
        required String unit,
        required String? readingId,
        required int? existingPrevious,
        required int? existingCurrent,
        required bool confirmed,
        required int? requestedPrevious,
        required int requestedCurrent,
      }) async {
        if (!requested || existingCurrent == null || readingId == null) return;
        if (!confirmed || existingPrevious == null) {
          throw StateError(
            'Chỉ số $unit trong kỳ không ở trạng thái xác nhận.',
          );
        }
        final nextPrevious = requestedPrevious ?? existingPrevious;
        if (nextPrevious < 0 || requestedCurrent < nextPrevious) {
          throw FormatException(
            'Chỉ số $unit kỳ này không được nhỏ hơn kỳ trước.',
          );
        }
        if (nextPrevious != existingPrevious ||
            requestedCurrent != existingCurrent) {
          await _adjustConfirmedUtilityReading(
            uid: uid,
            ownerId: ownerId,
            roomId: roomId,
            propertyId: propertyId,
            utilityType: utilityType,
            unit: unit,
            billingPeriod: billingPeriod,
            readingId: readingId,
            previousReading: nextPrevious,
            currentReading: requestedCurrent,
            reason: note.trim().isEmpty
                ? 'Điều chỉnh chỉ số trước khi phát hành hóa đơn $billingPeriod.'
                : note.trim(),
          );
        }
      }

      await adjustIfChanged(
        requested: recordElectricity,
        utilityType: 'ELECTRICITY',
        unit: 'kWh',
        readingId: existingPeriodReading.electricityReadingId,
        existingPrevious: existingPeriodReading.electricityPreviousReading,
        existingCurrent: existingPeriodReading.electricityKwh,
        confirmed: existingPeriodReading.electricityConfirmed,
        requestedPrevious: initialElectricityPreviousReading,
        requestedCurrent: electricityKwh,
      );
      await adjustIfChanged(
        requested: recordWater,
        utilityType: 'WATER',
        unit: 'm³',
        readingId: existingPeriodReading.waterReadingId,
        existingPrevious: existingPeriodReading.waterPreviousReading,
        existingCurrent: existingPeriodReading.waterM3,
        confirmed: existingPeriodReading.waterConfirmed,
        requestedPrevious: initialWaterPreviousReading,
        requestedCurrent: waterM3,
      );
      if (existingPeriodReading.electricityKwh != null) {
        recordElectricity = false;
      }
      if (existingPeriodReading.waterM3 != null) recordWater = false;
      if (!recordElectricity && !recordWater) return existingPeriodReading;
    }
    if (readings.any(
      (reading) => reading.effectivePeriodStart.isAfter(selectedPeriod),
    )) {
      throw StateError(
        'Chỉ có thể ghi kỳ sau kỳ gần nhất đã xác nhận. Tải lại dữ liệu.',
      );
    }

    UtilityReadingRecord? latestFor(int? Function(UtilityReadingRecord) value) {
      for (final reading in readings) {
        if (value(reading) != null) return reading;
      }
      return null;
    }

    final priorElectricityRecord = latestFor(
      (reading) => reading.electricityKwh,
    );
    final priorWaterRecord = latestFor((reading) => reading.waterM3);
    final priorElectricity = priorElectricityRecord?.electricityKwh;
    final priorWater = priorWaterRecord?.waterM3;
    final previousElectricity =
        initialElectricityPreviousReading ?? priorElectricity;
    final previousWater = initialWaterPreviousReading ?? priorWater;
    if ((recordElectricity && previousElectricity == null) ||
        (recordWater && previousWater == null)) {
      throw const FormatException(
        'Chưa có kỳ trước. Nhập chỉ số bàn giao ban đầu cho công tơ cần ghi.',
      );
    }
    final electricityPrevious = previousElectricity ?? 0;
    final waterPrevious = previousWater ?? 0;
    if ((recordElectricity && electricityPrevious < 0) ||
        (recordWater && waterPrevious < 0)) {
      throw const FormatException('Chỉ số bàn giao không được âm.');
    }
    if ((recordElectricity && electricityKwh < electricityPrevious) ||
        (recordWater && waterM3 < waterPrevious)) {
      throw const FormatException(
        'Chỉ số mới không được nhỏ hơn chỉ số đã xác nhận gần nhất.',
      );
    }

    final electricityId = '${roomId}_${periodKey}_ELECTRICITY';
    final waterId = '${roomId}_${periodKey}_WATER';
    final electricityRef = _firestore
        .collection('UtilityReadings')
        .doc(electricityId);
    final waterRef = _firestore.collection('UtilityReadings').doc(waterId);
    final electricityAdjustmentRef = _firestore
        .collection('UtilityReadingAdjustments')
        .doc(electricityId);
    final waterAdjustmentRef = _firestore
        .collection('UtilityReadingAdjustments')
        .doc(waterId);
    final electricityLockRef = _firestore
        .collection('UtilityReadingLocks')
        .doc('${roomId}_ELECTRICITY');
    final waterLockRef = _firestore
        .collection('UtilityReadingLocks')
        .doc('${roomId}_WATER');
    final electricityPreviousId = priorElectricityRecord?.electricityReadingId;
    final waterPreviousId = priorWaterRecord?.waterReadingId;
    final electricityPreviousRef =
        !recordElectricity || electricityPreviousId == null
        ? null
        : _firestore.collection('UtilityReadings').doc(electricityPreviousId);
    final waterPreviousRef = !recordWater || waterPreviousId == null
        ? null
        : _firestore.collection('UtilityReadings').doc(waterPreviousId);

    await _roomOperation('Xác nhận chỉ số điện nước', () async {
      await _firestore.runTransaction((transaction) async {
        final refs = <DocumentReference<Map<String, dynamic>>>[
          roomRef,
          _firestore.collection('Properties').doc(propertyId),
          if (recordElectricity) electricityRef,
          if (recordWater) waterRef,
          if (recordElectricity) electricityLockRef,
          if (recordWater) waterLockRef,
          if (electricityPreviousRef != null) electricityPreviousRef,
          if (waterPreviousRef != null) waterPreviousRef,
        ];
        final snapshots = await Future.wait(
          refs.map((reference) => transaction.get(reference)),
        );
        final byPath = <String, DocumentSnapshot<Map<String, dynamic>>>{
          for (var index = 0; index < refs.length; index++)
            refs[index].path: snapshots[index],
        };
        final room = byPath[roomRef.path]!;
        final property = byPath['Properties/$propertyId']!;
        if (!room.exists ||
            room.data()?['property_id'] != propertyId ||
            !property.exists ||
            property.data()?['owner_id'] != ownerId ||
            (_isManager &&
                !_operationContext!.canOperateOn(
                  propertyId,
                  'utilityReadings',
                ))) {
          throw StateError('Phòng không còn thuộc nhà trọ của tài khoản.');
        }
        if ((recordElectricity && byPath[electricityRef.path]!.exists) ||
            (recordWater && byPath[waterRef.path]!.exists)) {
          throw StateError('Kỳ $billingPeriod đã có chỉ số xác nhận.');
        }
        void checkPrior({
          required String type,
          required String lockPath,
          required String? previousId,
          required int? sourceValue,
        }) {
          final lock = byPath[lockPath]!;
          if (lock.exists) {
            final lockData = lock.data()!;
            if (previousId == null ||
                lockData['owner_id'] != ownerId ||
                lockData['property_id'] != propertyId ||
                lockData['room_id'] != roomId ||
                lockData['utility_type'] != type ||
                lockData['current_reading_id'] != previousId) {
              throw StateError(
                'Lịch sử chỉ số ${type == 'ELECTRICITY' ? 'điện' : 'nước'} vừa thay đổi. Tải lại dữ liệu.',
              );
            }
          } else if (previousId == null) {
            return;
          }
          if (sourceValue == null) {
            throw StateError('Không tìm thấy chỉ số kỳ trước đã xác nhận.');
          }
          final previousSnapshot = byPath['UtilityReadings/$previousId'];
          final data = previousSnapshot?.data();
          if (data == null ||
              data['room_id'] != roomId ||
              data['property_id'] != propertyId ||
              data['utility_type'] != type ||
              data['reading_status'] != 'CONFIRMED' ||
              data['current_reading'] != sourceValue) {
            throw StateError('Chỉ số kỳ trước vừa thay đổi. Tải lại dữ liệu.');
          }
        }

        if (recordElectricity) {
          checkPrior(
            type: 'ELECTRICITY',
            lockPath: electricityLockRef.path,
            previousId: electricityPreviousId,
            sourceValue: priorElectricity,
          );
        }
        if (recordWater) {
          checkPrior(
            type: 'WATER',
            lockPath: waterLockRef.path,
            previousId: waterPreviousId,
            sourceValue: priorWater,
          );
        }

        Map<String, dynamic> readingData({
          required String type,
          required String unit,
          required int previous,
          required int current,
          required String? previousId,
        }) => {
          'room_id': roomId,
          'property_id': propertyId,
          'utility_type': type,
          'unit': unit,
          'billing_period': billingPeriod,
          'period_month': billingMonth,
          'period_year': billingYear,
          'period_start': Timestamp.fromDate(selectedPeriod),
          'previous_reading': previous,
          'current_reading': current,
          'previous_reading_id': previousId,
          'reading_status': 'CONFIRMED',
          'recorded_at': FieldValue.serverTimestamp(),
          'recorded_by': uid,
          'confirmed_at': FieldValue.serverTimestamp(),
          'confirmed_by': uid,
          'note': note.trim(),
        };
        if (recordElectricity) {
          if (priorElectricity != null &&
              electricityPrevious != priorElectricity) {
            transaction.set(electricityAdjustmentRef, {
              'target_reading_id': electricityId,
              'room_id': roomId,
              'property_id': propertyId,
              'utility_type': 'ELECTRICITY',
              'billing_period': billingPeriod,
              'source_reading_id': electricityPreviousId,
              'original_previous_reading': priorElectricity,
              'adjusted_previous_reading': electricityPrevious,
              'current_reading': electricityKwh,
              'reason': note.trim(),
              'created_by': uid,
              'created_at': FieldValue.serverTimestamp(),
            });
          }
          transaction.set(
            electricityRef,
            readingData(
              type: 'ELECTRICITY',
              unit: 'kWh',
              previous: previousElectricity!,
              current: electricityKwh,
              previousId: electricityPreviousId,
            ),
          );
        }
        if (recordWater) {
          if (priorWater != null && waterPrevious != priorWater) {
            transaction.set(waterAdjustmentRef, {
              'target_reading_id': waterId,
              'room_id': roomId,
              'property_id': propertyId,
              'utility_type': 'WATER',
              'billing_period': billingPeriod,
              'source_reading_id': waterPreviousId,
              'original_previous_reading': priorWater,
              'adjusted_previous_reading': waterPrevious,
              'current_reading': waterM3,
              'reason': note.trim(),
              'created_by': uid,
              'created_at': FieldValue.serverTimestamp(),
            });
          }
          transaction.set(
            waterRef,
            readingData(
              type: 'WATER',
              unit: 'm³',
              previous: previousWater!,
              current: waterM3,
              previousId: waterPreviousId,
            ),
          );
        }
        void writeLock({
          required DocumentReference<Map<String, dynamic>> reference,
          required DocumentSnapshot<Map<String, dynamic>> before,
          required String type,
          required String readingId,
        }) {
          final data = {
            'owner_id': ownerId,
            'property_id': propertyId,
            'room_id': roomId,
            'utility_type': type,
            'current_reading_id': readingId,
            'updated_at': FieldValue.serverTimestamp(),
          };
          if (before.exists) {
            transaction.update(reference, data);
          } else {
            transaction.set(reference, data);
          }
        }

        if (recordElectricity) {
          writeLock(
            reference: electricityLockRef,
            before: byPath[electricityLockRef.path]!,
            type: 'ELECTRICITY',
            readingId: electricityId,
          );
        }
        if (recordWater) {
          writeLock(
            reference: waterLockRef,
            before: byPath[waterLockRef.path]!,
            type: 'WATER',
            readingId: waterId,
          );
        }
      });
    });
    _checkSession(uid);
    return UtilityReadingRecord(
      id: '${roomId}_$periodKey',
      roomId: roomId,
      propertyId: propertyId,
      billingPeriod: billingPeriod,
      periodStart: selectedPeriod,
      recordedAt: DateTime.now(),
      electricityKwh: recordElectricity ? electricityKwh : null,
      waterM3: recordWater ? waterM3 : null,
      note: note.trim(),
      electricityPreviousReading: recordElectricity
          ? electricityPrevious
          : null,
      waterPreviousReading: recordWater ? previousWater : null,
      electricityReadingId: recordElectricity ? electricityId : null,
      waterReadingId: recordWater ? waterId : null,
      electricityPreviousReadingId: recordElectricity
          ? electricityPreviousId
          : null,
      waterPreviousReadingId: recordWater ? waterPreviousId : null,
      recordedBy: uid,
    );
  }

  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required int floorCount,
    required PropertyStatus status,
  }) async {
    final uid = _uid();
    final ref = _firestore.collection('Properties').doc();
    await ref.set({
      'owner_id': uid,
      'property_name': name.trim(),
      'address': address.trim(),
      'floor_count': floorCount,
      'contact_info': <String, dynamic>{},
      'note': '',
      'property_status': _propertyStatus(status),
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
    final created = await ref.get(_server);
    _checkSession(uid);
    return _property(created);
  }

  Future<void> updateProperty(PropertyRecord property) async {
    final uid = _uid();
    if (property.ownerId != uid) {
      throw StateError('Không có quyền sửa nhà trọ.');
    }
    await _firestore.collection('Properties').doc(property.id).update({
      'property_name': property.name.trim(),
      'address': property.address.trim(),
      if (property.floorCount != null) 'floor_count': property.floorCount,
      'property_status': _propertyStatus(property.status),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
  }

  Future<RoomRecord> addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
    RoomStatus status = RoomStatus.vacant,
    String note = '',
    RoomUtilityBillingConfig utilityBilling = const RoomUtilityBillingConfig(),
  }) async {
    final uid = _uid();
    await _roomOperation(
      'Đọc nhà trọ',
      () => _checkPropertyOwner(propertyId, uid),
    );
    final existing = await _roomOperation(
      'Kiểm tra mã phòng',
      () => _firestore
          .collection('Rooms')
          .where('property_id', isEqualTo: propertyId)
          .get(_server),
    );
    _checkSession(uid);
    if (existing.docs.any(
      (room) => (room.data()['room_number'] as String?)?.trim() == code.trim(),
    )) {
      throw StateError('Mã phòng đã tồn tại trong nhà trọ này.');
    }
    final ref = _firestore.collection('Rooms').doc();
    final roomData = <String, dynamic>{
      'property_id': propertyId,
      'room_number': code.trim(),
      'floor': floor,
      'area': areaSqm,
      'base_rent': rentVnd,
      'room_status': _roomStatus(status),
      'note': note.trim(),
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
      ...RoomUtilityBillingConfigModel.toMap(utilityBilling),
    };
    if (_contractRoomLocks) {
      final batch = _firestore.batch();
      batch.set(ref, roomData);
      batch.set(_firestore.collection('ContractRoomLocks').doc(ref.id), {
        'owner_id': uid,
        'property_id': propertyId,
        'room_id': ref.id,
        'contract_id': null,
        'updated_at': FieldValue.serverTimestamp(),
      });
      await _roomOperation('Tạo phòng và khóa hợp đồng', batch.commit);
    } else {
      await _roomOperation('Tạo phòng', () => ref.set(roomData));
    }
    return RoomRecord(
      id: ref.id,
      code: code.trim(),
      propertyId: propertyId,
      floor: floor,
      areaSqm: areaSqm,
      rentVnd: rentVnd,
      type: null,
      status: status,
      photoAsset: '',
      note: note.trim(),
      utilityBilling: utilityBilling,
    );
  }

  Future<void> updateRoom(RoomRecord room) async {
    final uid = _uid();
    final ref = _firestore.collection('Rooms').doc(room.id);
    final existing = _room(await ref.get(_server));
    _checkSession(uid);
    if (existing.propertyId != room.propertyId) {
      throw StateError('Không thể chuyển phòng sang nhà trọ khác.');
    }
    await _checkPropertyOwner(existing.propertyId, uid);
    await ref.update({
      'room_number': room.code.trim(),
      if (room.floor != null) 'floor': room.floor,
      'area': room.areaSqm,
      'base_rent': room.rentVnd,
      'room_status': _roomStatus(room.status),
      'note': room.note,
      ...RoomUtilityBillingConfigModel.toMap(room.utilityBilling),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
  }

  Future<void> updateRoomStatus(RoomRecord room, RoomStatus status) async {
    final uid = _uid();
    final ref = _firestore.collection('Rooms').doc(room.id);
    final existing = _room(await ref.get(_server));
    _checkSession(uid);
    if (existing.propertyId != room.propertyId) {
      throw StateError('Nhà trọ của phòng đã thay đổi.');
    }
    await _checkPropertyOwner(existing.propertyId, uid);
    await ref.update({
      'room_status': _roomStatus(status),
      'updated_at': FieldValue.serverTimestamp(),
    });
    _checkSession(uid);
  }

  PropertyRecord _property(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null ||
        data['property_name'] is! String ||
        data['address'] is! String ||
        data['owner_id'] is! String ||
        (data['created_at'] != null && data['created_at'] is! Timestamp) ||
        (data['note'] != null && data['note'] is! String) ||
        (data['floor_count'] != null && data['floor_count'] is! int)) {
      throw const FormatException('Dữ liệu nhà trọ không hợp lệ.');
    }
    final status = switch (data['property_status']) {
      'ACTIVE' => PropertyStatus.active,
      'INACTIVE' => PropertyStatus.inactive,
      _ => throw const FormatException('Trạng thái nhà trọ không hợp lệ.'),
    };
    return PropertyRecord(
      id: snapshot.id,
      name: data['property_name'] as String,
      address: data['address'] as String,
      ownerId: data['owner_id'] as String,
      floorCount: data['floor_count'] as int?,
      createdAt: (data['created_at'] as Timestamp?)?.toDate(),
      status: status,
      photoAssets: propertyImages(data['image_url']),
      note: data['note'] as String?,
    );
  }

  static List<String> propertyImages(Object? value) {
    if (value is! String) return const [];
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return const [];
    }
    return [value];
  }

  RoomRecord _room(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    if (data == null ||
        data['room_number'] is! String ||
        data['property_id'] is! String ||
        data['area'] is! num ||
        data['base_rent'] is! int ||
        data['note'] is! String ||
        (data['floor'] != null && data['floor'] is! int) ||
        (data['room_type'] != null && data['room_type'] is! String)) {
      throw const FormatException('Dữ liệu phòng không hợp lệ.');
    }
    final status = switch (data['room_status']) {
      'AVAILABLE' => RoomStatus.vacant,
      'OCCUPIED' => RoomStatus.occupied,
      'MAINTENANCE' => RoomStatus.maintenance,
      _ => throw const FormatException('Trạng thái phòng không hợp lệ.'),
    };
    return RoomRecord(
      id: snapshot.id,
      code: data['room_number'] as String,
      propertyId: data['property_id'] as String,
      floor: data['floor'] as int?,
      areaSqm: (data['area'] as num).toDouble(),
      rentVnd: data['base_rent'] as int,
      type: data['room_type'] as String?,
      status: status,
      photoAsset: '',
      note: data['note'] as String,
      utilityBilling: RoomUtilityBillingConfigModel.fromMap(data),
      archived: data['archived_at'] != null,
    );
  }

  String _propertyStatus(PropertyStatus status) => switch (status) {
    PropertyStatus.active => 'ACTIVE',
    PropertyStatus.inactive => 'INACTIVE',
  };

  String _roomStatus(RoomStatus status) => switch (status) {
    RoomStatus.vacant => 'AVAILABLE',
    RoomStatus.occupied => 'OCCUPIED',
    RoomStatus.maintenance => 'MAINTENANCE',
  };
}

class _UtilityMeterSnapshot {
  const _UtilityMeterSnapshot({
    required this.id,
    required this.type,
    required this.previous,
    required this.current,
    required this.previousId,
    required this.periodStart,
    required this.recordedAt,
    required this.recordedBy,
    required this.note,
  });

  final String id;
  final String type;
  final int previous;
  final int current;
  final String? previousId;
  final DateTime periodStart;
  final DateTime recordedAt;
  final String? recordedBy;
  final String note;
}
