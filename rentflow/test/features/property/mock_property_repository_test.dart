import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/presentation/bloc/property_cubit.dart';
import 'package:rentflow/features/property/presentation/bloc/property_state.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

void main() {
  late MockRoomDataSource dataSource;
  late MockPropertyRepository propertyRepository;

  setUp(() {
    dataSource = MockRoomDataSource();
    propertyRepository = MockPropertyRepository(dataSource: dataSource);
  });

  test(
    'portfolio derives property and occupancy counts from linked rooms',
    () async {
      final portfolio = await propertyRepository.getPortfolio();
      final summaries = portfolio.summaries;

      expect(summaries, hasLength(3));
      expect(portfolio.inventory.rooms, hasLength(24));
      expect(portfolio.activePropertyCount, 2);
      expect(portfolio.inactivePropertyCount, 1);
      expect(
        summaries.map(
          (summary) => (
            summary.property.name,
            summary.totalRooms,
            summary.occupiedRooms,
            summary.vacantRooms,
          ),
        ),
        [('Nhà A', 10, 8, 2), ('Nhà B', 8, 7, 1), ('Nhà C', 6, 5, 1)],
      );
      final propertyIds = portfolio.inventory.properties
          .map((property) => property.id)
          .toSet();
      expect(
        portfolio.inventory.rooms.every(
          (room) => propertyIds.contains(room.propertyId),
        ),
        isTrue,
      );
      final houseA = await propertyRepository.getPropertyDetail('property-a');
      expect(houseA?.summary.totalRooms, 10);
      expect(houseA?.summary.occupiedRooms, 8);
      expect(
        houseA?.contractEntries
            .singleWhere((entry) => entry.room.code == 'A101')
            .tenant
            ?.fullName,
        'Nguyễn Văn An',
      );
      expect(
        houseA?.currentMonthInvoiceEntries.every(
          (entry) => entry.room.propertyId == 'property-a',
        ),
        isTrue,
      );
      expect(
        houseA?.currentMonthInvoiceEntries.any(
          (entry) => entry.room.code == 'A101',
        ),
        isTrue,
      );
      expect(
        houseA?.utilityReadings.any((reading) => reading.roomId == 'room-a101'),
        isTrue,
      );
    },
  );

  test('property search and status filters use property data', () async {
    final cubit = PropertyCubit(propertyRepository);
    addTearDown(cubit.close);
    await cubit.load();

    cubit.search('Võ Văn Ngân');
    expect(
      (cubit.state as PropertyLoaded).visibleProperties.single.property.name,
      'Nhà C',
    );
    cubit.search('TP. Thủ Đức');
    expect((cubit.state as PropertyLoaded).visibleProperties, hasLength(3));
    cubit.search('');
    cubit.filterByStatus(PropertyStatus.active);
    expect(
      (cubit.state as PropertyLoaded).visibleProperties.map(
        (summary) => summary.property.name,
      ),
      ['Nhà A', 'Nhà B'],
    );
  });

  test('property cubit refreshes the list after property mutations', () async {
    final cubit = PropertyCubit(propertyRepository);
    addTearDown(cubit.close);
    await cubit.load();

    final added = await cubit.addProperty(
      name: 'Nhà D',
      address: '10 Đường Demo',
      ownerId: 'demo-owner',
      floorCount: 2,
      status: PropertyStatus.active,
    );
    expect((cubit.state as PropertyLoaded).portfolio.summaries, hasLength(4));

    await cubit.updateProperty(added.copyWith(name: 'Nhà D đã sửa'));
    expect(
      (cubit.state as PropertyLoaded).portfolio.summaries.last.property.name,
      'Nhà D đã sửa',
    );

    await cubit.deleteProperty(added.id);
    expect((cubit.state as PropertyLoaded).portfolio.summaries, hasLength(3));
  });

  test(
    'property changes are shared with room repository and linked history',
    () async {
      final roomRepository = MockRoomRepository(dataSource: dataSource);
      final property = await propertyRepository.addProperty(
        name: 'Nhà D',
        address: '10 Đường Demo',
        ownerId: 'demo-owner',
        floorCount: 2,
        status: PropertyStatus.active,
      );
      final room = await roomRepository.addRoom(
        code: 'D101',
        propertyId: property.id,
        floor: 1,
        areaSqm: 28,
        rentVnd: 3000000,
        type: 'Phòng đơn',
      );

      var detail = await propertyRepository.getPropertyDetail(property.id);
      expect(detail?.summary.totalRooms, 1);
      expect(detail?.rooms.single.id, room.id);
      expect(detail?.summary.vacantRooms, 1);
      expect(detail?.currentMonthRevenueVnd, 0);

      await propertyRepository.updateProperty(
        property.copyWith(
          name: 'Nhà D đã sửa',
          status: PropertyStatus.inactive,
        ),
      );
      expect(
        (await propertyRepository.getPropertyDetail(
          property.id,
        ))?.summary.property.name,
        'Nhà D đã sửa',
      );
      await expectLater(
        propertyRepository.deleteProperty(property.id),
        throwsStateError,
      );

      detail = await propertyRepository.getPropertyDetail(property.id);
      expect(detail?.rooms.single.id, room.id);
    },
  );

  test('property with no linked rooms can be deleted', () async {
    final property = await propertyRepository.addProperty(
      name: 'Nhà trống',
      address: 'Không có phòng',
      ownerId: 'demo-owner',
      floorCount: 1,
      status: PropertyStatus.active,
    );

    await propertyRepository.deleteProperty(property.id);

    expect(await propertyRepository.getPropertyDetail(property.id), isNull);
  });
}
