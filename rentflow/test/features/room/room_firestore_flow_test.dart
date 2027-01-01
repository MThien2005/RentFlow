import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/router/owner_route_arguments.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/contract/data/repositories/mock_owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/renter/data/repositories/mock_renter_repository.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/domain/entities/room_utility_billing_config.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/room/presentation/bloc/room_state.dart';
import 'package:rentflow/features/room/presentation/pages/add_room_page.dart';
import 'package:rentflow/features/room/presentation/pages/room_detail_page.dart';

class _Repository extends MockRoomRepository {
  final property = PropertyRecord(
    id: 'house',
    name: 'Nhà thử',
    address: 'Địa chỉ',
    ownerId: 'owner',
    floorCount: null,
    createdAt: null,
    status: PropertyStatus.active,
    photoAssets: const [],
  );
  final rooms = <RoomRecord>[];
  bool failLoad = false;
  bool failWrite = false;
  bool failLoadAfterWrite = false;
  RoomDetail? detailOverride;
  Completer<RoomInventory>? pending;
  int? savedElectricity;
  int? savedWater;
  DateTime? savedPeriodStart;
  int? savedPreviousElectricity;
  int? savedPreviousWater;

  @override
  Future<RoomInventory> getInventory() async {
    if (pending case final future?) return future.future;
    if (failLoad) throw StateError('permission-denied');
    return RoomInventory(
      properties: [property],
      rooms: List.of(rooms),
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
    );
  }

  @override
  Future<RoomDetail?> getRoomDetail(String roomId) async {
    final detail = (await getInventory()).detailFor(roomId);
    return detailOverride ?? detail;
  }

  @override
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
    if (failWrite) throw StateError('write denied');
    final room = RoomRecord(
      id: 'new',
      code: code,
      propertyId: propertyId,
      floor: null,
      areaSqm: areaSqm,
      rentVnd: rentVnd,
      type: null,
      status: status,
      photoAsset: '',
      note: note,
      utilityBilling: utilityBilling,
    );
    rooms.add(room);
    if (failLoadAfterWrite) failLoad = true;
    return room;
  }

  @override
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
    savedElectricity = electricityKwh;
    savedWater = waterM3;
    savedPeriodStart = periodStart;
    savedPreviousElectricity = initialElectricityPreviousReading;
    savedPreviousWater = initialWaterPreviousReading;
    return UtilityReadingRecord(
      id: 'saved',
      roomId: roomId,
      propertyId: 'house',
      billingPeriod: '12/2026',
      recordedAt: DateTime(2026, 12),
      electricityKwh: recordElectricity ? electricityKwh : null,
      waterM3: recordWater ? waterM3 : null,
      electricityPreviousReading: initialElectricityPreviousReading,
      waterPreviousReading: initialWaterPreviousReading,
      electricityConfirmed: true,
      waterConfirmed: true,
      note: note,
    );
  }
}

void main() {
  testWidgets('utility reading can enter consumption instead of meter totals', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final repository = _Repository()
      ..rooms.add(
        const RoomRecord(
          id: 'real-room',
          code: 'P101',
          propertyId: 'house',
          floor: null,
          areaSqm: 25,
          rentVnd: 3000000,
          type: null,
          status: RoomStatus.occupied,
          photoAsset: '',
        ),
      );
    final detail = (await repository.getInventory()).detailFor('real-room')!;
    repository.detailOverride = RoomDetail(
      room: detail.room,
      property: detail.property,
      tenant: const TenantRecord(
        id: 'tenant',
        fullName: 'Người thuê',
        phone: '0901234567',
        roomId: 'real-room',
        linkState: TenantLinkState.linked,
      ),
      contract: ContractRecord(
        id: 'contract',
        roomId: 'real-room',
        tenantId: 'tenant',
        startDate: DateTime(2026),
        endDate: DateTime(2027, 12),
        depositVnd: 0,
        monthlyRentVnd: 3000000,
      ),
      invoices: const [],
      utilityReadings: [
        UtilityReadingRecord(
          id: 'prior-reading',
          roomId: 'real-room',
          recordedAt: DateTime(now.year, now.month - 1),
          periodStart: DateTime(now.year, now.month - 1),
          billingPeriod:
              '${DateTime(now.year, now.month - 1).month.toString().padLeft(2, '0')}/${DateTime(now.year, now.month - 1).year}',
          electricityKwh: 100,
          waterM3: 20,
        ),
      ],
      repairRequests: const [],
      businessDataAvailable: true,
      utilityReadingsAvailable: true,
      tenancyDataAvailable: true,
    );
    final cubit = RoomCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const RoomDetailPage(roomId: 'real-room'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ghi chỉ số'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kỳ ghi nhận:'), findsOneWidget);
    await tester.tap(find.textContaining('Kỳ ghi nhận:'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Previous month'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Số đã dùng'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(fields.at(0)).controller!.text, '100');
    await tester.enterText(fields.at(1), '8');
    expect(tester.widget<TextFormField>(fields.at(2)).controller!.text, '20');
    await tester.enterText(fields.at(3), '3');
    await tester.tap(find.text('Xác nhận chỉ số'));
    await tester.pumpAndSettle();

    expect(repository.savedElectricity, 108);
    expect(repository.savedWater, 23);
    expect(repository.savedPeriodStart, DateTime(now.year, now.month + 1));
    expect(repository.savedPreviousElectricity, isNull);
    expect(repository.savedPreviousWater, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('room detail shows actual tenancy and opens its contract', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository()
      ..rooms.add(
        const RoomRecord(
          id: 'real-room',
          code: 'P101',
          propertyId: 'house',
          floor: null,
          areaSqm: 25,
          rentVnd: 3000000,
          type: null,
          status: RoomStatus.occupied,
          photoAsset: '',
        ),
      );
    final original = (await repository.getInventory()).detailFor('real-room')!;
    repository.detailOverride = original.withTenancy(
      tenant: const TenantRecord(
        id: 'tenant',
        fullName: 'Người thuê thật',
        phone: '0901234567',
        roomId: 'real-room',
        email: 'tenant@example.invalid',
        linkState: TenantLinkState.pending,
      ),
      contract: ContractRecord(
        id: 'actual-contract',
        roomId: 'real-room',
        tenantId: 'tenant',
        startDate: DateTime(2026),
        endDate: DateTime(2099),
        depositVnd: 2500000,
        monthlyRentVnd: 5600000,
      ),
    );
    final cubit = RoomCubit(repository);
    addTearDown(cubit.close);
    Object? openedId;
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const RoomDetailPage(roomId: 'real-room'),
          onGenerateRoute: (settings) {
            if (settings.name != AppRoutes.contractDetails) return null;
            openedId = settings.arguments;
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Chi tiết thật')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Người thuê thật'), findsOneWidget);
    expect(find.textContaining('Chờ chủ nhà phê duyệt'), findsOneWidget);
    expect(find.text('actual-contract'), findsOneWidget);
    expect(find.text('5.600.000 đ/tháng'), findsOneWidget);
    expect(find.text('2.500.000 đ'), findsOneWidget);
    expect(find.text('Tạo hợp đồng'), findsNothing);
    await tester.ensureVisible(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle();
    expect(openedId, 'actual-contract');
    Navigator.of(tester.element(find.text('Chi tiết thật'))).pop();
    repository.detailOverride = original.withTenancy(
      tenant: const TenantRecord(
        id: 'tenant',
        fullName: 'Người thuê thật',
        phone: '0901234567',
        roomId: 'real-room',
        linkState: TenantLinkState.linked,
      ),
      contract: repository.detailOverride!.contract,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã liên kết RentFlow'), findsOneWidget);
    final recordUtilities = find
        .ancestor(of: find.text('Ghi chỉ số'), matching: find.byType(InkWell))
        .first;
    final createInvoice = find
        .ancestor(of: find.text('Tạo hóa đơn'), matching: find.byType(InkWell))
        .first;
    expect(tester.widget<InkWell>(recordUtilities).onTap, isNull);
    expect(tester.widget<InkWell>(createInvoice).onTap, isNotNull);
  });

  testWidgets('inconsistent room prevents creation and read errors can retry', (
    tester,
  ) async {
    final repository = _Repository()
      ..rooms.add(
        const RoomRecord(
          id: 'real-room',
          code: 'P101',
          propertyId: 'house',
          floor: null,
          areaSqm: 25,
          rentVnd: 3000000,
          type: null,
          status: RoomStatus.vacant,
          photoAsset: '',
        ),
      );
    final original = (await repository.getInventory()).detailFor('real-room')!;
    repository.detailOverride = original.withTenancy(inconsistent: true);
    final cubit = RoomCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const RoomDetailPage(roomId: 'real-room'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Dữ liệu phòng và hợp đồng chưa nhất quán'),
      findsNWidgets(2),
    );
    expect(find.text('Tạo hợp đồng'), findsNothing);
    repository.failLoad = true;
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const RoomDetailPage(
            key: ValueKey('retry'),
            roomId: 'real-room',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    repository.failLoad = false;
    repository.detailOverride = original.withTenancy();
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có người thuê'), findsOneWidget);
    expect(find.text('Chưa có hợp đồng'), findsOneWidget);
  });

  testWidgets(
    'room detail enables only lifecycle removal when real data is available',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository()
        ..rooms.add(
          const RoomRecord(
            id: 'real-room',
            code: 'P101',
            propertyId: 'house',
            floor: null,
            areaSqm: 25.5,
            rentVnd: 3000000,
            type: null,
            status: RoomStatus.vacant,
            photoAsset: '',
          ),
        );
      final cubit = RoomCubit(repository);
      addTearDown(cubit.close);
      RoomFormRouteArguments? statusArguments;
      RoomFormRouteArguments? editArguments;
      await tester.pumpWidget(
        RepositoryProvider<OwnerContractRepository>.value(
          value: MockOwnerContractRepository(
            roomRepository: repository,
            renterRepository: MockRenterRepository(roomRepository: repository),
          ),
          child: BlocProvider.value(
            value: cubit,
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const RoomDetailPage(roomId: 'real-room'),
              onGenerateRoute: (settings) {
                if (settings.name == AppRoutes.roomStatus) {
                  statusArguments =
                      settings.arguments as RoomFormRouteArguments;
                } else if (settings.name == AppRoutes.roomEdit) {
                  editArguments = settings.arguments as RoomFormRouteArguments;
                } else {
                  return null;
                }
                return MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Cập nhật phòng')),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Phòng P101'), findsOneWidget);
      expect(find.text('25.5 m²'), findsOneWidget);
      expect(find.text('3.000.000 đ/tháng'), findsOneWidget);
      expect(find.text('Thông tin'), findsOneWidget);
      expect(find.text('Lịch sử'), findsOneWidget);
      expect(find.text('Người thuê'), findsOneWidget);
      expect(find.text('Hợp đồng hiện tại'), findsOneWidget);
      expect(find.text('Dữ liệu người thuê chưa được kết nối'), findsOneWidget);
      expect(find.text('Dữ liệu hợp đồng chưa được kết nối'), findsOneWidget);
      expect(find.text('Chưa có người thuê'), findsNothing);
      expect(find.text('Chưa có hợp đồng'), findsNothing);
      final readingsAction = find
          .ancestor(of: find.text('Ghi chỉ số'), matching: find.byType(InkWell))
          .first;
      expect(tester.widget<InkWell>(readingsAction).onTap, isNull);
      final invoiceAction = find
          .ancestor(
            of: find.text('Tạo hóa đơn'),
            matching: find.byType(InkWell),
          )
          .first;
      expect(tester.widget<InkWell>(invoiceAction).onTap, isNotNull);
      await tester.tap(find.text('Tạo hóa đơn'));
      await tester.pump();
      expect(
        find.text('Phòng chưa có hợp đồng thuê hợp lệ.'),
        findsOneWidget,
      );
      final create = find
          .ancestor(
            of: find.text('Tạo hợp đồng'),
            matching: find.byType(InkWell),
          )
          .first;
      expect(tester.widget<InkWell>(create).onTap, isNotNull);
      await tester.ensureVisible(find.text('Tạo hợp đồng'));
      await tester.tap(find.text('Tạo hợp đồng'));
      await tester.pumpAndSettle();
      expect(find.text('Tạo hợp đồng mới'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cập nhật trạng thái'));
      await tester.tap(find.text('Cập nhật trạng thái'));
      await tester.pumpAndSettle();
      expect(statusArguments?.roomId, 'real-room');
      Navigator.of(tester.element(find.text('Cập nhật phòng'))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Chỉnh sửa').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chỉnh sửa').first);
      await tester.pumpAndSettle();
      expect(editArguments?.roomId, 'real-room');
      Navigator.of(tester.element(find.text('Cập nhật phòng'))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Xóa hoặc lưu trữ phòng'));
      await tester.tap(find.text('Xóa hoặc lưu trữ phòng'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa hoặc lưu trữ phòng?'), findsOneWidget);
      expect(
        find.textContaining('Phòng P101 chỉ bị xóa vĩnh viễn'),
        findsOneWidget,
      );
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'load failure is not empty success and reset discards stale result',
    () async {
      final repository = _Repository()..failLoad = true;
      final cubit = RoomCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<RoomFailure>());
      repository.failLoad = false;
      repository.pending = Completer<RoomInventory>();
      final loading = cubit.load();
      cubit.reset();
      repository.pending!.complete(
        const RoomInventory(
          properties: [],
          rooms: [],
          tenants: [],
          contracts: [],
          invoices: [],
          utilityReadings: [],
          repairRequests: [],
        ),
      );
      await loading;
      expect(cubit.state, isA<RoomLoading>());
    },
  );

  testWidgets(
    'form validates, surfaces write failure and refreshes after create',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository()..failWrite = true;
      final cubit = RoomCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AddRoomPage(),
                    ),
                  ),
                  child: const Text('Mở form'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở form'));
      await tester.pumpAndSettle();
      final inputs = find.byType(TextFormField);
      await tester.enterText(inputs.at(0), 'A101');
      await tester.enterText(inputs.at(1), '1');
      await tester.enterText(inputs.at(2), '30.5');
      await tester.enterText(inputs.at(3), '1000000');
      await tester.enterText(inputs.at(4), 'Ghi chú thật');
      await tester.ensureVisible(find.text('Thêm phòng').last);
      await tester.tap(find.text('Thêm phòng').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('write denied'), findsOneWidget);
      expect(repository.rooms, isEmpty);
      repository.failWrite = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm phòng').last);
      await tester.pumpAndSettle();
      expect(repository.rooms.single.areaSqm, 30.5);
      expect(repository.rooms.single.note, 'Ghi chú thật');
      expect((cubit.state as RoomLoaded).inventory.rooms.single.id, 'new');
      expect(find.text('Mở form'), findsOneWidget);
    },
  );

  testWidgets('a saved room is not retried when the refresh fails', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository()..failLoadAfterWrite = true;
    final cubit = RoomCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AddRoomPage()),
                ),
                child: const Text('Mở form'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở form'));
    await tester.pumpAndSettle();
    final inputs = find.byType(TextFormField);
    await tester.enterText(inputs.at(0), 'P102');
    await tester.enterText(inputs.at(1), '1');
    await tester.enterText(inputs.at(2), '30');
    await tester.enterText(inputs.at(3), '5600000');
    await tester.ensureVisible(find.text('Thêm phòng').last);
    await tester.tap(find.text('Thêm phòng').last);
    await tester.pumpAndSettle();
    expect(repository.rooms, hasLength(1));
    expect(find.text('Mở form'), findsOneWidget);
    expect(
      find.textContaining('Đã tạo phòng nhưng không thể tải lại'),
      findsOneWidget,
    );
    expect(find.textContaining('không tạo lại phòng'), findsOneWidget);
  });
}
