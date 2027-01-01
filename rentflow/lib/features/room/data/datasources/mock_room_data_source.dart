import '../../domain/entities/room_records.dart';
import '../../domain/entities/room_utility_billing_config.dart';

class MockRoomDataSource {
  MockRoomDataSource() {
    _seed();
  }

  static const roomPhoto = 'assets/images/room_sample.png';
  static const propertyPhotos = [
    'assets/images/rentflow_login_hero.png',
    'assets/images/rentflow_login_hero_day.png',
  ];
  static const propertyPhotosDayFirst = [
    'assets/images/rentflow_login_hero_day.png',
    'assets/images/rentflow_login_hero.png',
  ];
  final List<PropertyRecord> _properties = [
    PropertyRecord(
      id: 'property-a',
      name: 'Nhà A',
      address: '123 Lê Văn Việt, TP. Thủ Đức, TP.HCM',
      ownerId: 'demo-owner',
      floorCount: 5,
      createdAt: DateTime(2025, 3, 10),
      status: PropertyStatus.active,
      photoAssets: propertyPhotos,
    ),
    PropertyRecord(
      id: 'property-b',
      name: 'Nhà B',
      address: '45 Đặng Văn Bi, TP. Thủ Đức, TP.HCM',
      ownerId: 'demo-owner',
      floorCount: 4,
      createdAt: DateTime(2025, 6, 18),
      status: PropertyStatus.active,
      photoAssets: propertyPhotosDayFirst,
    ),
    PropertyRecord(
      id: 'property-c',
      name: 'Nhà C',
      address: '78 Võ Văn Ngân, TP. Thủ Đức, TP.HCM',
      ownerId: 'demo-owner',
      floorCount: 3,
      createdAt: DateTime(2025, 1, 22),
      status: PropertyStatus.inactive,
      photoAssets: propertyPhotos,
    ),
  ];

  final List<RoomRecord> _rooms = [];
  final List<TenantRecord> _tenants = [];
  final List<ContractRecord> _contracts = [];
  final List<InvoiceRecord> _invoices = [];
  final List<UtilityReadingRecord> _utilityReadings = [];
  final List<RepairRequestRecord> _repairRequests = [];
  int _nextId = 1;

  RoomInventory getInventory() => _inventory();

  RoomDetail? getRoomDetail(String roomId) => _inventory().detailFor(roomId);

  PropertyRecord addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) {
    final property = PropertyRecord(
      id: _id('property'),
      name: name.trim(),
      address: address.trim(),
      ownerId: ownerId,
      floorCount: floorCount,
      createdAt: DateTime.now(),
      status: status,
      photoAssets: propertyPhotos,
    );
    _properties.add(property);
    return property;
  }

  void updateProperty(PropertyRecord updatedProperty) {
    final index = _properties.indexWhere(
      (property) => property.id == updatedProperty.id,
    );
    if (index < 0) throw StateError('Không tìm thấy nhà trọ cần cập nhật.');
    _properties[index] = updatedProperty.copyWith(
      name: updatedProperty.name.trim(),
      address: updatedProperty.address.trim(),
    );
  }

  void deleteProperty(String propertyId) {
    final index = _properties.indexWhere(
      (property) => property.id == propertyId,
    );
    if (index < 0) throw StateError('Không tìm thấy nhà trọ cần xóa.');
    final linkedRoomCount = _rooms
        .where((room) => room.propertyId == propertyId)
        .length;
    if (linkedRoomCount > 0) {
      throw StateError(
        'Không thể xóa nhà trọ vì còn $linkedRoomCount phòng liên kết.',
      );
    }
    _properties.removeAt(index);
  }

  void deleteRoom(String roomId) =>
      _rooms.removeWhere((room) => room.id == roomId);

  RoomRecord addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
    RoomStatus status = RoomStatus.vacant,
    String note = '',
    RoomUtilityBillingConfig utilityBilling = const RoomUtilityBillingConfig(),
  }) {
    if (!_properties.any((property) => property.id == propertyId)) {
      throw StateError('Không tìm thấy nhà trọ đã chọn.');
    }
    if (_rooms.any(
      (room) => room.code.toLowerCase() == code.trim().toLowerCase(),
    )) {
      throw StateError('Mã phòng đã tồn tại.');
    }
    final room = RoomRecord(
      id: _id('room'),
      code: code.trim().toUpperCase(),
      propertyId: propertyId,
      floor: floor,
      areaSqm: areaSqm,
      rentVnd: rentVnd,
      type: type,
      status: status,
      note: note,
      photoAsset: roomPhoto,
      utilityBilling: utilityBilling,
    );
    _rooms.add(room);
    return room;
  }

  void updateRoom(RoomRecord updatedRoom) {
    final index = _rooms.indexWhere((room) => room.id == updatedRoom.id);
    if (index < 0) throw StateError('Không tìm thấy phòng cần cập nhật.');
    if (_rooms.any(
      (room) =>
          room.id != updatedRoom.id &&
          room.code.toLowerCase() == updatedRoom.code.trim().toLowerCase(),
    )) {
      throw StateError('Mã phòng đã tồn tại.');
    }
    if (!_properties.any((property) => property.id == updatedRoom.propertyId)) {
      throw StateError('Không tìm thấy nhà trọ đã chọn.');
    }
    _rooms[index] = updatedRoom.copyWith(
      code: updatedRoom.code.trim().toUpperCase(),
    );
  }

  ContractRecord createTenancy({
    required String roomId,
    required String fullName,
    required String phone,
    required int depositVnd,
  }) {
    final index = _rooms.indexWhere((room) => room.id == roomId);
    if (index < 0) throw StateError('Không tìm thấy phòng.');
    final room = _rooms[index];
    if (room.status != RoomStatus.vacant) {
      throw StateError('Phòng này đã có người thuê.');
    }
    if (depositVnd < 0) {
      throw StateError('Tiền cọc không được nhỏ hơn 0.');
    }

    final tenant = TenantRecord(
      id: _id('tenant'),
      fullName: fullName.trim(),
      phone: phone.trim(),
      roomId: roomId,
    );
    final now = DateTime.now();
    final contract = ContractRecord(
      id: 'HD-${room.code}-001',
      roomId: roomId,
      tenantId: tenant.id,
      startDate: now,
      endDate: DateTime(now.year + 1, now.month, now.day),
      depositVnd: depositVnd,
    );
    _tenants.add(tenant);
    _contracts.add(contract);
    _rooms[index] = room.copyWith(
      status: RoomStatus.occupied,
      tenantId: tenant.id,
    );
    return contract;
  }

  UtilityReadingRecord addUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
    DateTime? periodStart,
    bool recordElectricity = true,
    bool recordWater = true,
  }) {
    _requireRoom(roomId);
    if (electricityKwh < 0 || waterM3 < 0) {
      throw const FormatException('Chỉ số không được âm.');
    }
    final reading = UtilityReadingRecord(
      id: _id('reading'),
      roomId: roomId,
      recordedAt: DateTime.now(),
      electricityKwh: electricityKwh,
      waterM3: waterM3,
      note: note.trim(),
      periodStart: periodStart,
      electricityPreviousReading: initialElectricityPreviousReading,
      waterPreviousReading: initialWaterPreviousReading,
    );
    _utilityReadings.add(reading);
    return reading;
  }

  InvoiceRecord createInvoice(
    String roomId, {
    String? billingPeriod,
    DateTime? dueDate,
    List<InvoiceChargeRecord> charges = const [],
  }) {
    final detail = getRoomDetail(roomId);
    if (detail == null) throw StateError('Không tìm thấy phòng.');
    final contract = detail.contract;
    if (contract == null || detail.tenant == null) {
      throw StateError('Phòng chưa có hợp đồng để tạo hóa đơn.');
    }
    final now = DateTime.now();
    final period =
        billingPeriod ?? '${now.month.toString().padLeft(2, '0')}/${now.year}';
    if (_invoices.any(
      (invoice) => invoice.roomId == roomId && invoice.billingPeriod == period,
    )) {
      throw StateError('Phòng đã có hóa đơn cho kỳ $period.');
    }
    final amount = charges.isEmpty
        ? detail.room.rentVnd
        : charges.fold(0, (total, charge) => total + charge.amount);
    final invoice = InvoiceRecord(
      id: _id('invoice'),
      roomId: roomId,
      contractId: contract.id,
      amountVnd: amount,
      billingPeriod: period,
      dueDate: dueDate ?? now.add(const Duration(days: 14)),
      status: InvoiceStatus.unpaid,
      charges: List.unmodifiable(charges),
    );
    _invoices.add(invoice);
    return invoice;
  }

  InvoiceRecord markInvoicePaid(String invoiceId) {
    final index = _invoices.indexWhere((item) => item.id == invoiceId);
    if (index < 0) throw StateError('Không tìm thấy hóa đơn.');
    if (_invoices[index].status == InvoiceStatus.paid) {
      throw StateError('Hóa đơn đã được thanh toán.');
    }
    return _invoices[index] = _invoices[index].markPaid(DateTime.now());
  }

  RepairRequestRecord updateRepairStatus(
    String requestId,
    RepairStatus status,
  ) {
    final index = _repairRequests.indexWhere((item) => item.id == requestId);
    if (index < 0) throw StateError('Không tìm thấy yêu cầu sửa chữa.');
    final current = _repairRequests[index];
    if (current.status == RepairStatus.completed ||
        current.status == RepairStatus.rejected) {
      throw StateError('Yêu cầu đã kết thúc, không thể cập nhật.');
    }
    return _repairRequests[index] = current.withStatus(status, DateTime.now());
  }

  RepairRequestRecord createRepairRequest({
    required String roomId,
    required String title,
  }) {
    _requireRoom(roomId);
    final request = RepairRequestRecord(
      id: _id('repair'),
      roomId: roomId,
      title: title.trim(),
      createdAt: DateTime.now(),
      status: RepairStatus.open,
    );
    _repairRequests.add(request);
    return request;
  }

  RoomInventory _inventory() => RoomInventory(
    properties: List.unmodifiable(_properties),
    rooms: List.unmodifiable(_rooms),
    tenants: List.unmodifiable(_tenants),
    contracts: List.unmodifiable(_contracts),
    invoices: List.unmodifiable(_invoices),
    utilityReadings: List.unmodifiable(_utilityReadings),
    repairRequests: List.unmodifiable(_repairRequests),
  );

  void _requireRoom(String roomId) {
    if (!_rooms.any((room) => room.id == roomId)) {
      throw StateError('Không tìm thấy phòng.');
    }
  }

  String _id(String prefix) => '$prefix-${_nextId++}';

  void _seed() {
    const roomCodes = [
      [
        'A101',
        'A102',
        'A103',
        'A104',
        'A201',
        'A202',
        'A203',
        'A204',
        'A301',
        'A302',
      ],
      ['B101', 'B102', 'B103', 'B104', 'B201', 'B202', 'B203', 'B204'],
      ['C101', 'C102', 'C103', 'C104', 'C201', 'C204'],
    ];
    const vacantRooms = {'A102', 'A202', 'B103', 'C201'};
    const tenantNames = [
      'Nguyễn Văn An',
      'Trần Thị Bình',
      'Lê Minh Châu',
      'Phạm Quốc Dũng',
      'Hoàng Thu Hà',
      'Võ Thành Hưng',
      'Đặng Ngọc Lan',
      'Bùi Anh Minh',
      'Đỗ Thanh Nga',
      'Nguyễn Hoàng Phúc',
      'Trần Gia Quân',
      'Lê Thảo Vy',
      'Phạm Minh Khoa',
      'Vũ Ngọc Mai',
      'Đinh Tuấn Kiệt',
      'Mai Phương Linh',
      'Cao Đức Long',
      'Hồ Thanh Tâm',
      'Lý Khánh Toàn',
      'Tạ Bảo Trân',
    ];

    var occupiedIndex = 0;
    final now = DateTime.now();
    for (
      var propertyIndex = 0;
      propertyIndex < roomCodes.length;
      propertyIndex++
    ) {
      for (var index = 0; index < roomCodes[propertyIndex].length; index++) {
        final code = roomCodes[propertyIndex][index];
        final property = _properties[propertyIndex];
        final isVacant = vacantRooms.contains(code);
        final rent = code == 'A101'
            ? 2500000
            : 2500000 + propertyIndex * 300000 + (index % 4) * 200000;
        final room = RoomRecord(
          id: 'room-${code.toLowerCase()}',
          code: code,
          propertyId: property.id,
          floor: index < 4
              ? 1
              : index < 8
              ? 2
              : 3,
          areaSqm: code == 'A101' ? 25 : 23 + (index % 4) * 2,
          rentVnd: rent,
          type: 'Phòng đơn',
          status: isVacant ? RoomStatus.vacant : RoomStatus.occupied,
          photoAsset: roomPhoto,
          tenantId: isVacant ? null : 'tenant-${code.toLowerCase()}',
        );
        _rooms.add(room);
        if (isVacant) continue;

        final tenant = TenantRecord(
          id: room.tenantId!,
          fullName: tenantNames[occupiedIndex],
          phone: '0987 ${654 + occupiedIndex} ${321 + occupiedIndex}',
          roomId: room.id,
        );
        _tenants.add(tenant);
        final endsSoon = code == 'A103' || code == 'B203';
        final contract = ContractRecord(
          id: 'HD-$code-001',
          roomId: room.id,
          tenantId: tenant.id,
          startDate: now.subtract(const Duration(days: 180)),
          endDate: endsSoon
              ? now.add(Duration(days: code == 'A103' ? 24 : 38))
              : now.add(const Duration(days: 180)),
          depositVnd: rent * 2,
        );
        _contracts.add(contract);
        final billingMonth = now.month.toString().padLeft(2, '0');
        _invoices.add(
          InvoiceRecord(
            id: 'INV-$code-$billingMonth',
            roomId: room.id,
            contractId: contract.id,
            amountVnd: rent + 250000,
            billingPeriod: '$billingMonth/${now.year}',
            dueDate: now.subtract(const Duration(days: 12)),
            status: code == 'A101' || code == 'B104'
                ? InvoiceStatus.unpaid
                : InvoiceStatus.paid,
          ),
        );
        final previousMonth = DateTime(now.year, now.month - 1, 1);
        final previousBillingMonth = previousMonth.month.toString().padLeft(
          2,
          '0',
        );
        _invoices.add(
          InvoiceRecord(
            id: 'INV-$code-$previousBillingMonth',
            roomId: room.id,
            contractId: contract.id,
            amountVnd: rent + 180000,
            billingPeriod: '$previousBillingMonth/${previousMonth.year}',
            dueDate: now.subtract(const Duration(days: 42)),
            status: InvoiceStatus.paid,
          ),
        );
        if (code == 'A101') {
          _utilityReadings.addAll([
            UtilityReadingRecord(
              id: 'READ-A101-09',
              roomId: room.id,
              recordedAt: DateTime(now.year, now.month - 1, 1),
              electricityKwh: 1240,
              waterM3: 86,
              note: 'Kỳ trước',
            ),
            UtilityReadingRecord(
              id: 'READ-A101-10',
              roomId: room.id,
              recordedAt: DateTime(now.year, now.month, 1),
              electricityKwh: 1386,
              waterM3: 91,
              note: 'Kỳ hiện tại',
            ),
          ]);
        } else {
          _utilityReadings.add(
            UtilityReadingRecord(
              id: 'READ-$code-10',
              roomId: room.id,
              recordedAt: DateTime(now.year, now.month, 1),
              electricityKwh: 820 + index * 36,
              waterM3: 54 + index * 3,
              note: 'Kỳ hiện tại',
            ),
          );
        }
        occupiedIndex++;
      }
    }
    _seedRepairs(now);
  }

  void _seedRepairs(DateTime now) {
    RepairRequestRecord repair(
      int number,
      String code,
      String title,
      String issueType,
      String description,
      RepairStatus status,
      int daysAgo,
    ) {
      final createdAt = DateTime(
        now.year,
        now.month,
        now.day,
        9,
        15,
      ).subtract(Duration(days: daysAgo));
      return RepairRequestRecord(
        id: 'repair-${number.toString().padLeft(4, '0')}',
        roomId: 'room-${code.toLowerCase()}',
        title: title,
        createdAt: createdAt,
        status: status,
        issueType: issueType,
        description: description,
        updatedAt: status == RepairStatus.open
            ? null
            : createdAt.add(const Duration(hours: 1, minutes: 15)),
      );
    }

    _repairRequests.addAll([
      repair(
        28,
        'A204',
        'Sửa ổ khóa phòng A204',
        'door_lock',
        'Ổ khóa cửa chính bị kẹt, khó mở.',
        RepairStatus.completed,
        16,
      ),
      repair(
        29,
        'B204',
        'Sửa cửa phòng B204',
        'door_lock',
        'Bản lề cửa bị lệch, cửa không đóng khít.',
        RepairStatus.rejected,
        14,
      ),
      repair(
        30,
        'A203',
        'Sửa điều hòa phòng A203',
        'air_conditioner',
        'Điều hòa chạy nhưng không mát.',
        RepairStatus.completed,
        12,
      ),
      repair(
        31,
        'A301',
        'Sửa đèn phòng A301',
        'electricity',
        'Đèn phòng ngủ nhấp nháy rồi tắt.',
        RepairStatus.inProgress,
        9,
      ),
      repair(
        32,
        'A101',
        'Sửa vòi nước phòng A101',
        'water',
        'Vòi nước bị rò rỉ, chảy liên tục.',
        RepairStatus.inProgress,
        8,
      ),
      repair(
        33,
        'B104',
        'Mạng Internet chập chờn phòng B104',
        'internet',
        'Wi-Fi mất kết nối nhiều lần mỗi ngày.',
        RepairStatus.open,
        2,
      ),
    ]);
  }
}
