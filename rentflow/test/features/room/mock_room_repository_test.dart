import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

void main() {
  late MockRoomRepository repository;

  setUp(() {
    repository = MockRoomRepository();
  });

  test('inventory starts with linked 3-property, 24-room demo data', () async {
    final inventory = await repository.getInventory();

    expect(inventory.properties, hasLength(3));
    expect(inventory.rooms, hasLength(24));
    expect(inventory.occupiedRoomCount, 20);
    expect(inventory.vacantRoomCount, 4);
    expect(inventory.expiringContractCount, 2);
    expect(inventory.openRepairCount, 3);

    final room = inventory.rooms.singleWhere((item) => item.code == 'A101');
    final detail = await repository.getRoomDetail(room.id);
    expect(detail?.room.rentVnd, 2500000);
    expect(detail?.tenant?.fullName, 'Nguyễn Văn An');
    expect(detail?.contract?.roomId, room.id);
    expect(detail?.contract?.tenantId, detail?.tenant?.id);
    expect(
      detail?.invoices.every(
        (invoice) =>
            invoice.roomId == room.id &&
            invoice.contractId == detail.contract?.id,
      ),
      isTrue,
    );
    expect(detail?.utilityReadings, isNotEmpty);
    expect(
      detail?.utilityReadings.every((item) => item.roomId == room.id),
      isTrue,
    );
    final vacant = inventory.rooms.singleWhere((item) => item.code == 'A102');
    final vacantDetail = await repository.getRoomDetail(vacant.id);
    expect(vacantDetail?.tenant, isNull);
    expect(vacantDetail?.contract, isNull);
  });

  test(
    'contract creation stores the entered deposit and retains room links',
    () async {
      final inventory = await repository.getInventory();
      final vacant = inventory.rooms.singleWhere((room) => room.code == 'A102');
      final beforeTenancy = await repository.getRoomDetail(vacant.id);
      expect(beforeTenancy?.contract, isNull);
      final contract = await repository.createTenancy(
        roomId: vacant.id,
        fullName: 'Lê Minh Tâm',
        phone: '0901 234 567',
        depositVnd: 750000,
      );
      final detail = await repository.getRoomDetail(vacant.id);

      expect(detail?.room.status, RoomStatus.occupied);
      expect(detail?.tenant?.fullName, 'Lê Minh Tâm');
      expect(detail?.contract?.id, contract.id);
      expect(detail?.contract?.depositVnd, 750000);
      expect(detail?.contract?.roomId, vacant.id);
      expect(detail?.invoices, isEmpty);

      final invoice = await repository.createInvoice(vacant.id);
      final reading = await repository.addUtilityReading(
        roomId: vacant.id,
        electricityKwh: 1450,
        waterM3: 92,
        note: 'Tháng này',
      );
      final repair = await repository.createRepairRequest(
        roomId: vacant.id,
        title: 'Kiểm tra máy nước nóng',
      );
      final updated = await repository.getRoomDetail(vacant.id);

      expect(invoice.roomId, vacant.id);
      expect(invoice.contractId, contract.id);
      expect(updated?.invoices.single.id, invoice.id);
      expect(updated?.utilityReadings.single.id, reading.id);
      expect(updated?.repairRequests.single.id, repair.id);
      expect((await repository.getInventory()).occupiedRoomCount, 21);
    },
  );

  test('a newly added vacant room has no contract or deposit', () async {
    final room = await repository.addRoom(
      code: 'D101',
      propertyId: 'property-a',
      floor: 1,
      areaSqm: 28,
      rentVnd: 3000000,
      type: 'Phòng đơn',
    );
    final detail = await repository.getRoomDetail(room.id);

    expect(room.status, RoomStatus.vacant);
    expect(detail?.tenant, isNull);
    expect(detail?.contract, isNull);
  });

  test('a negative contract deposit does not create a tenancy', () async {
    final inventory = await repository.getInventory();
    final vacant = inventory.rooms.singleWhere((room) => room.code == 'A102');

    await expectLater(
      repository.createTenancy(
        roomId: vacant.id,
        fullName: 'Lê Minh Tâm',
        phone: '0901 234 567',
        depositVnd: -1,
      ),
      throwsStateError,
    );

    final detail = await repository.getRoomDetail(vacant.id);
    expect(detail?.room.status, RoomStatus.vacant);
    expect(detail?.tenant, isNull);
    expect(detail?.contract, isNull);
  });
}
