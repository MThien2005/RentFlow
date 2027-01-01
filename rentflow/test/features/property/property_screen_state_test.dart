import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/router/owner_route_arguments.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/domain/entities/property_portfolio.dart';
import 'package:rentflow/features/property/domain/repositories/property_repository.dart';
import 'package:rentflow/features/property/presentation/bloc/property_cubit.dart';
import 'package:rentflow/features/property/presentation/pages/property_detail_page.dart';
import 'package:rentflow/features/property/presentation/pages/property_management_page.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';

class _EmptyRepository extends MockPropertyRepository {
  _EmptyRepository() : super(dataSource: MockRoomDataSource());
  bool failLoad = false;

  @override
  Future<PropertyPortfolio> getPortfolio() async {
    if (failLoad) throw StateError('Mất kết nối');
    return const PropertyPortfolio(
      RoomInventory(
        properties: [],
        rooms: [],
        tenants: [],
        contracts: [],
        invoices: [],
        utilityReadings: [],
        repairRequests: [],
        businessDataAvailable: false,
      ),
    );
  }

  @override
  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) async => throw StateError('Ghi thất bại');
}

class _PropertyOnlyRepository extends MockPropertyRepository {
  _PropertyOnlyRepository() : super(dataSource: MockRoomDataSource());

  final property = PropertyRecord(
    id: 'house-1',
    name: 'TQB',
    address: '735 TQB',
    ownerId: 'owner',
    floorCount: 3,
    createdAt: DateTime(2025, 3, 10),
    status: PropertyStatus.active,
    photoAssets: const [],
    note: 'Ghi chú thật',
  );
  final List<PropertyRecord> otherProperties = [];
  String? deletedPropertyId;

  @override
  Future<PropertyPortfolio> getPortfolio() async => PropertyPortfolio(
    RoomInventory(
      properties: [property, ...otherProperties],
      rooms: const [],
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    ),
  );

  @override
  Future<PropertyDetail?> getPropertyDetail(String propertyId) async {
    return PropertyPortfolio(
      RoomInventory(
        properties: [property],
        rooms: const [],
        tenants: const [],
        contracts: const [],
        invoices: const [],
        utilityReadings: const [],
        repairRequests: const [],
        businessDataAvailable: false,
      ),
    ).detailFor(propertyId);
  }

  @override
  Future<PropertyRemovalAction> deleteProperty(String propertyId) async {
    deletedPropertyId = propertyId;
    return PropertyRemovalAction.deleted;
  }
}

class _DeniedRooms extends MockRoomRepository {
  @override
  Future<RoomInventory> getInventory() async =>
      throw StateError('permission-denied');
}

class _DeniedContracts extends Fake implements OwnerContractRepository {
  @override
  Future<OwnerContractDirectory> getDirectory() async =>
      throw StateError('permission-denied');
}

class _ContractDirectoryRepository extends Fake
    implements OwnerContractRepository {
  OwnerContractDirectory directory = const OwnerContractDirectory(
    contracts: [],
    properties: [(id: 'house-1', name: 'TQB'), (id: 'house-2', name: 'Khác')],
  );
  Completer<void>? wait;
  bool fail = false;
  ContractDraft? saved;

  @override
  Future<OwnerContractDirectory> getDirectory() async {
    await wait?.future;
    if (fail) throw StateError('permission-denied');
    return directory;
  }

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async => null;

  @override
  Future<String> createContract(ContractDraft draft) async {
    saved = draft;
    directory = OwnerContractDirectory(
      contracts: [...directory.contracts, _contract('NEW', draft.propertyId)],
      properties: directory.properties,
    );
    return 'NEW';
  }
}

OwnerContract _contract(String id, String propertyId, {bool ended = false}) =>
    OwnerContract(
      contractId: id,
      contractEnded: ended,
      createdAt: DateTime(2025),
      createdByName: 'Owner',
      depositAmount: 500000,
      endDate: DateTime(2030, 3, 10),
      monthlyRent: 5600000,
      moveInDate: DateTime(2025, 2, 1),
      startDate: DateTime(2025, 1, 10),
      representativeTenantId: 'tenant',
      tenantName: 'Người thuê',
      tenantPhone: '0901234567',
      roomId: 'room-$id',
      roomCode: 'P$id',
      propertyId: propertyId,
      propertyName: 'TQB',
      address: '735 TQB',
      photoAsset: '',
      signedAt: DateTime(2025),
    );

class _AvailableRooms extends MockRoomRepository {
  _AvailableRooms(this.property);

  final PropertyRecord property;
  final List<PropertyRecord> otherProperties = [];
  final List<RoomRecord> rooms = [];
  bool failLoad = false;
  Completer<void>? waitForLoad;

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async =>
      (await getInventory()).detailFor(roomId);

  @override
  Future<RoomInventory> getInventory() async {
    await waitForLoad?.future;
    if (failLoad) throw StateError('permission-denied');
    return RoomInventory(
      properties: [property, ...otherProperties],
      rooms: List.of(rooms),
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }
}

void main() {
  testWidgets('property list exposes and invokes safe deletion action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _PropertyOnlyRepository();
    final property = PropertyCubit(repository);
    final room = RoomCubit(_DeniedRooms());
    final mockAuth = MockAuthRepository();
    final auth = AuthCubit(
      signIn: SignInWithCredentials(mockAuth),
      signOut: SignOut(mockAuth),
    );
    addTearDown(property.close);
    addTearDown(room.close);
    addTearDown(auth.close);
    await tester.runAsync(
      () => auth.signIn('admin123', 'admin123', UserRole.owner),
    );
    await property.load();
    room.load();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: room),
          BlocProvider.value(value: auth),
        ],
        child: const MaterialApp(home: PropertyManagementPage()),
      ),
    );
    await tester.pumpAndSettle();

    final menu = find.byTooltip('Thao tác nhà trọ').first;
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    final deleteAction = find.text('Xóa nhà trọ').last;
    expect(deleteAction, findsOneWidget);
    expect(find.text('Tạm thời chưa khả dụng'), findsNothing);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    expect(find.text('Xóa hoặc lưu trữ nhà trọ?'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();

    expect(repository.deletedPropertyId, 'house-1');
    expect(find.text('Đã xóa nhà trọ chưa phát sinh lịch sử.'), findsOneWidget);
  });

  testWidgets('empty is actionable and write errors are not success', (
    tester,
  ) async {
    final repository = _EmptyRepository();
    final property = PropertyCubit(repository);
    final mockAuth = MockAuthRepository();
    final auth = AuthCubit(
      signIn: SignInWithCredentials(mockAuth),
      signOut: SignOut(mockAuth),
    );
    addTearDown(property.close);
    addTearDown(auth.close);
    await tester.runAsync(
      () => auth.signIn('admin123', 'admin123', UserRole.owner),
    );
    await property.load();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: auth),
        ],
        child: const MaterialApp(home: PropertyManagementPage()),
      ),
    );
    expect(
      find.text(
        'Bạn chưa có nhà trọ nào. Hãy thêm nhà trọ đầu tiên để bắt đầu quản lý.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Thêm nhà trọ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Nhà kiểm thử');
    await tester.enterText(find.byType(TextFormField).at(1), 'Địa chỉ');
    await tester.tap(find.text('Thêm nhà trọ').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ghi thất bại'), findsOneWidget);
    expect(find.text('Đã thêm Nhà kiểm thử.'), findsNothing);
    repository.failLoad = true;
    await property.load();
    await tester.pumpAndSettle();
    expect(find.textContaining('Mất kết nối'), findsOneWidget);
    expect(find.textContaining('Bạn chưa có nhà trọ nào'), findsNothing);
  });

  testWidgets('property detail shows layout without inventing business data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final property = PropertyCubit(_PropertyOnlyRepository());
    final room = RoomCubit(_DeniedRooms());
    addTearDown(property.close);
    addTearDown(room.close);
    RoomListRouteArguments? arguments;

    await tester.pumpWidget(
      RepositoryProvider<OwnerContractRepository>.value(
        value: _DeniedContracts(),
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: property),
            BlocProvider.value(value: room),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const PropertyDetailPage(propertyId: 'house-1'),
            onGenerateRoute: (settings) {
              if (settings.name != AppRoutes.rooms) return null;
              arguments = settings.arguments as RoomListRouteArguments;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Danh sách phòng')),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nhà trọ TQB'), findsOneWidget);
    expect(find.text('735 TQB'), findsOneWidget);
    expect(find.text('Thông tin cơ bản'), findsOneWidget);
    expect(find.text('3 tầng'), findsOneWidget);
    expect(find.text('10/03/2025'), findsOneWidget);
    expect(find.text('Ghi chú thật'), findsOneWidget);
    expect(find.text('Chưa kết nối'), findsWidgets);
    expect(find.text('0 phòng'), findsNothing);
    expect(find.text('0%'), findsNothing);
    expect(find.text('0 đ'), findsNothing);
    expect(find.text('Quản lý phòng'), findsOneWidget);
    expect(find.text('Thêm phòng'), findsOneWidget);
    expect(find.text('Tạo hợp đồng'), findsOneWidget);
    expect(find.byTooltip('Tạo hợp đồng'), findsOneWidget);

    await tester.tap(find.text('Phòng').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.text('Nhà trọ chưa có phòng.'), findsNothing);
    await tester.tap(find.text('Hợp đồng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.text('Nhà trọ chưa có hợp đồng.'), findsNothing);
    await tester.tap(find.text('Doanh thu'));
    await tester.pumpAndSettle();
    expect(find.text('Dữ liệu doanh thu chưa được kết nối.'), findsOneWidget);

    await tester.tap(find.text('Thêm phòng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    await tester.tap(find.text('Quản lý phòng'));
    await tester.pumpAndSettle();
    expect(arguments?.propertyId, 'house-1');
    expect(find.text('Danh sách phòng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add room shortcut uses the selected property', (tester) async {
    final repository = _PropertyOnlyRepository();
    final property = PropertyCubit(repository);
    final room = RoomCubit(_AvailableRooms(repository.property));
    addTearDown(property.close);
    addTearDown(room.close);
    Object? arguments;
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: room),
        ],
        child: MaterialApp(
          home: const PropertyDetailPage(propertyId: 'house-1'),
          onGenerateRoute: (settings) {
            if (settings.name != AppRoutes.roomAdd) return null;
            arguments = settings.arguments;
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Form phòng')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm phòng'));
    await tester.pumpAndSettle();
    expect(arguments, 'house-1');
    expect(find.text('Form phòng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contracts load, retry, filter and open the correct contract', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final properties = _PropertyOnlyRepository();
    final property = PropertyCubit(properties);
    final room = RoomCubit(_AvailableRooms(properties.property));
    final contracts = _ContractDirectoryRepository()
      ..wait = Completer<void>()
      ..fail = true;
    addTearDown(property.close);
    addTearDown(room.close);
    Object? opened;
    await tester.pumpWidget(
      RepositoryProvider<OwnerContractRepository>.value(
        value: contracts,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: property),
            BlocProvider.value(value: room),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const PropertyDetailPage(propertyId: 'house-1'),
            onGenerateRoute: (settings) {
              if (settings.name != AppRoutes.contractDetails) return null;
              opened = settings.arguments;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Chi tiết hợp đồng')),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hợp đồng').first);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    contracts.wait!.complete();
    contracts.wait = null;
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.text('Nhà trọ chưa có hợp đồng.'), findsNothing);
    contracts.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Nhà trọ chưa có hợp đồng.'), findsOneWidget);

    contracts.directory = OwnerContractDirectory(
      properties: contracts.directory.properties,
      contracts: [
        _contract('ACTIVE', 'house-1'),
        _contract('ENDED', 'house-1', ended: true),
        _contract('OTHER', 'house-2'),
      ],
    );
    await tester.tap(find.text('Tổng quan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hợp đồng').first);
    await tester.pumpAndSettle();
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('ENDED'), findsOneWidget);
    expect(find.text('OTHER'), findsNothing);
    expect(find.text('Đã kết thúc'), findsOneWidget);
    expect(find.text('5.600.000 đ/tháng'), findsNWidgets(2));
    expect(find.text('10/01/2025 – 10/03/2030'), findsNWidgets(2));
    await tester.tap(find.text('ACTIVE'));
    await tester.pumpAndSettle();
    expect(opened, 'ACTIVE');
    expect(find.text('Chi tiết hợp đồng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create contract restricts rooms and refreshes the list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final properties = _PropertyOnlyRepository();
    final rooms = _AvailableRooms(properties.property);
    final property = PropertyCubit(properties);
    final room = RoomCubit(rooms);
    final contracts = _ContractDirectoryRepository();
    addTearDown(property.close);
    addTearDown(room.close);
    await tester.pumpWidget(
      RepositoryProvider<OwnerContractRepository>.value(
        value: contracts,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: property),
            BlocProvider.value(value: room),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const PropertyDetailPage(propertyId: 'house-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo hợp đồng'));
    await tester.pumpAndSettle();
    expect(
      find.text('Nhà trọ này hiện không có phòng đủ điều kiện tạo hợp đồng.'),
      findsOneWidget,
    );
    final otherProperty = PropertyRecord(
      id: 'house-2',
      name: 'Nhà khác',
      address: '',
      ownerId: 'owner',
      floorCount: 1,
      createdAt: null,
      status: PropertyStatus.active,
      photoAssets: const [],
    );
    rooms.otherProperties.add(otherProperty);
    rooms.rooms.addAll([
      const RoomRecord(
        id: 'room-1',
        code: 'P101',
        propertyId: 'house-1',
        floor: null,
        areaSqm: 20,
        rentVnd: 1000000,
        type: null,
        status: RoomStatus.vacant,
        photoAsset: '',
      ),
      const RoomRecord(
        id: 'room-2',
        code: 'P999',
        propertyId: 'house-2',
        floor: null,
        areaSqm: 20,
        rentVnd: 1000000,
        type: null,
        status: RoomStatus.vacant,
        photoAsset: '',
      ),
    ]);
    await tester.tap(find.text('Hợp đồng').first);
    await tester.pumpAndSettle();
    expect(find.text('Nhà trọ chưa có hợp đồng.'), findsOneWidget);
    await tester.tap(find.text('Tạo hợp đồng'));
    await tester.pumpAndSettle();
    expect(find.text('P101'), findsOneWidget);
    expect(find.text('P999'), findsNothing);
    await tester.tap(find.text('P101'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo hợp đồng mới'), findsOneWidget);
    expect(find.text('TQB'), findsWidgets);
    expect(find.text('Nhà khác'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Họ và tên'),
      'Nguyen Van A',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Số điện thoại'),
      '0901234567',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tiền cọc (đ)'),
      '500000',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo hợp đồng'));
    await tester.pumpAndSettle();
    expect(contracts.saved?.propertyId, 'house-1');
    expect(contracts.saved?.roomId, 'room-1');
    expect(find.text('NEW'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('property cards show real room counts and recover from errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final properties = _PropertyOnlyRepository();
    final otherProperty = PropertyRecord(
      id: 'house-2',
      name: 'Nhà khác',
      address: 'Địa chỉ khác',
      ownerId: 'owner',
      floorCount: 1,
      createdAt: null,
      status: PropertyStatus.active,
      photoAssets: const [],
    );
    properties.otherProperties.add(otherProperty);
    final repository = _AvailableRooms(properties.property)
      ..otherProperties.add(otherProperty)
      ..waitForLoad = Completer<void>()
      ..rooms.addAll([
        const RoomRecord(
          id: 'room-1',
          code: 'P101',
          propertyId: 'house-1',
          floor: null,
          areaSqm: 15,
          rentVnd: 1000000,
          type: null,
          status: RoomStatus.occupied,
          photoAsset: '',
        ),
        const RoomRecord(
          id: 'room-2',
          code: 'P102',
          propertyId: 'house-1',
          floor: null,
          areaSqm: 15,
          rentVnd: 1000000,
          type: null,
          status: RoomStatus.vacant,
          photoAsset: '',
        ),
        const RoomRecord(
          id: 'room-3',
          code: 'P103',
          propertyId: 'house-1',
          floor: null,
          areaSqm: 15,
          rentVnd: 1000000,
          type: null,
          status: RoomStatus.maintenance,
          photoAsset: '',
        ),
      ]);
    final property = PropertyCubit(properties);
    final room = RoomCubit(repository);
    final mockAuth = MockAuthRepository();
    final auth = AuthCubit(
      signIn: SignInWithCredentials(mockAuth),
      signOut: SignOut(mockAuth),
    );
    addTearDown(property.close);
    addTearDown(room.close);
    addTearDown(auth.close);
    await property.load();
    room.load();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: room),
          BlocProvider.value(value: auth),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const PropertyManagementPage(),
        ),
      ),
    );
    expect(find.text('Đang tải số phòng...'), findsNWidgets(2));
    expect(find.text('0 phòng'), findsNothing);

    repository.waitForLoad!.complete();
    repository.waitForLoad = null;
    await tester.pumpAndSettle();
    room.filterByProperty('house-2');
    await tester.pump();
    expect(find.text('3 phòng'), findsOneWidget);
    expect(find.text('1 thuê'), findsOneWidget);
    expect(find.text('1 trống'), findsOneWidget);
    expect(find.text('0 phòng'), findsOneWidget);
    expect(find.text('0 thuê'), findsOneWidget);
    expect(find.text('0 trống'), findsOneWidget);

    repository.failLoad = true;
    await room.load();
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.text('Chưa tải được số phòng'), findsNWidgets(2));
    expect(find.text('0 phòng'), findsNothing);
    repository.failLoad = false;
    repository.rooms[0] = repository.rooms[0].copyWith(
      status: RoomStatus.vacant,
    );
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('3 phòng'), findsOneWidget);
    expect(find.text('2 trống'), findsOneWidget);

    repository.otherProperties.clear();
    await room.load();
    await tester.pumpAndSettle();
    expect(
      find.text('Không thể tải số phòng của một số nhà trọ.'),
      findsOneWidget,
    );
    expect(find.text('3 phòng'), findsOneWidget);
    expect(find.text('Chưa tải được số phòng'), findsOneWidget);
    repository.otherProperties.add(otherProperty);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('0 phòng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('room tab loads, retries, filters and reflects updated rooms', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final properties = _PropertyOnlyRepository();
    final repository = _AvailableRooms(properties.property)
      ..waitForLoad = Completer<void>();
    final property = PropertyCubit(properties);
    final room = RoomCubit(repository);
    addTearDown(property.close);
    addTearDown(room.close);
    Object? openedRoom;

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: room),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const PropertyDetailPage(propertyId: 'house-1'),
          onGenerateRoute: (settings) {
            if (settings.name != AppRoutes.roomDetails) return null;
            openedRoom = settings.arguments;
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Chi tiết phòng')),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Phòng').first);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Nhà trọ chưa có phòng.'), findsNothing);

    repository.failLoad = true;
    repository.waitForLoad!.complete();
    repository.waitForLoad = null;
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    expect(find.text('Nhà trọ chưa có phòng.'), findsNothing);

    repository.failLoad = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Nhà trọ chưa có phòng.'), findsOneWidget);

    final otherProperty = PropertyRecord(
      id: 'house-2',
      name: 'Nhà khác',
      address: 'Địa chỉ khác',
      ownerId: 'owner',
      floorCount: 1,
      createdAt: null,
      status: PropertyStatus.active,
      photoAssets: const [],
    );
    repository.otherProperties.add(otherProperty);
    repository.rooms.addAll([
      const RoomRecord(
        id: 'room-1',
        code: 'P101',
        propertyId: 'house-1',
        floor: null,
        areaSqm: 15.5,
        rentVnd: 2000000,
        type: null,
        status: RoomStatus.vacant,
        photoAsset: '',
      ),
      const RoomRecord(
        id: 'room-2',
        code: 'P999',
        propertyId: 'house-2',
        floor: 1,
        areaSqm: 20,
        rentVnd: 3000000,
        type: null,
        status: RoomStatus.occupied,
        photoAsset: '',
      ),
    ]);
    await room.load();
    room.filterByProperty('house-2');
    await tester.pumpAndSettle();
    expect(find.text('P101'), findsOneWidget);
    expect(find.text('P999'), findsNothing);
    expect(find.textContaining('15.5 m²'), findsOneWidget);
    expect(find.text('Giá niêm yết: 2.000.000 đ/tháng'), findsOneWidget);
    expect(find.text('Trống'), findsOneWidget);

    await tester.tap(find.text('P101'));
    await tester.pumpAndSettle();
    expect(openedRoom, 'room-1');
    Navigator.of(tester.element(find.text('Chi tiết phòng'))).pop();
    await tester.pumpAndSettle();
    repository.rooms[0] = repository.rooms[0].copyWith(
      status: RoomStatus.occupied,
    );
    await room.load();
    await tester.pumpAndSettle();
    expect(find.text('Đang thuê'), findsOneWidget);
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();
    expect(find.text('1 phòng'), findsWidgets);
    expect(find.text('0 phòng'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Chưa kết nối'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
