import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/bill/data/repositories/mock_invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/domain/repositories/invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/usecases/invoice_creation_usecases.dart';
import 'package:rentflow/features/bill/presentation/bloc/invoice_creation_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/invoice_creation_page.dart';
import 'package:rentflow/features/manager/bill/data/manager_invoice_creation_repository.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/manager/dashboard/domain/usecases/resolve_manager_access.dart';
import 'package:rentflow/features/manager/service/data/manager_scoped_service_repository.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';
import 'package:rentflow/features/service/data/datasources/mock_service_data_source.dart';
import 'package:rentflow/features/service/data/repositories/mock_service_repository.dart';
import 'package:rentflow/features/utility/domain/entities/utility_rate.dart';
import 'package:rentflow/core/utils/vn_format.dart';
import 'package:rentflow/features/bill/domain/services/invoice_rent_calculator.dart';

class _UtilityRatesInvoiceRepository implements InvoiceCreationRepository {
  _UtilityRatesInvoiceRepository(this.inner, {this.confirmedMeters = false});

  final InvoiceCreationRepository inner;
  final bool confirmedMeters;

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) async {
    final catalog = await inner.getCatalog(
      propertyId: propertyId,
      periodStart: periodStart,
    );
    return InvoiceCreationCatalog(
      rooms: catalog.rooms,
      services: catalog.services,
      rentVndByRoomId: catalog.rentVndByRoomId,
      rentDaysByRoomId: catalog.rentDaysByRoomId,
      servicePricesByRoomId: catalog.servicePricesByRoomId,
      utilityChargesByRoomId: confirmedMeters
          ? {
              for (final room in catalog.rooms)
                room.room.id: const [
                  InvoiceUtilityCharge(
                    type: InvoiceChargeType.electricity,
                    readingId: 'electricity-confirmed',
                    rateId: 'electricity-rate',
                    previousReading: 100,
                    currentReading: 100,
                    unit: 'kWh',
                    unitPrice: 3500,
                    quantity: 0,
                    amount: 0,
                  ),
                  InvoiceUtilityCharge(
                    type: InvoiceChargeType.water,
                    readingId: 'water-confirmed',
                    rateId: 'water-rate',
                    previousReading: 50,
                    currentReading: 50,
                    unit: 'm³',
                    unitPrice: 12000,
                    quantity: 0,
                    amount: 0,
                  ),
                ],
            }
          : catalog.utilityChargesByRoomId,
      utilityPreviousReadingsByRoomId: {
        for (final room in catalog.rooms)
          room.room.id: const {
            InvoiceChargeType.electricity: 100,
            InvoiceChargeType.water: 50,
          },
      },
      utilityTypesWithCurrentReadingsByRoomId: confirmedMeters
          ? {
              for (final room in catalog.rooms)
                room.room.id: const {
                  InvoiceChargeType.electricity,
                  InvoiceChargeType.water,
                },
            }
          : catalog.utilityTypesWithCurrentReadingsByRoomId,
      utilityServicePricesByRoomId: catalog.utilityServicePricesByRoomId,
      utilityRatesByRoomId: {
        for (final room in catalog.rooms)
          room.room.id: const {
            InvoiceChargeType.electricity: InvoiceUtilityRate(
              id: 'electricity-rate',
              type: InvoiceChargeType.electricity,
              utilityType: UtilityType.electricity,
              unit: 'kWh',
              unitPrice: 3500,
            ),
            InvoiceChargeType.water: InvoiceUtilityRate(
              id: 'water-rate',
              type: InvoiceChargeType.water,
              utilityType: UtilityType.water,
              unit: 'm³',
              unitPrice: 12000,
            ),
          },
      },
      roomsWithIssuedInvoices: catalog.roomsWithIssuedInvoices,
      warnings: catalog.warnings,
    );
  }

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) => inner.recordUtilityReadings(
    roomId: roomId,
    periodStart: periodStart,
    electricityPreviousReading: electricityPreviousReading,
    electricityCurrentReading: electricityCurrentReading,
    waterPreviousReading: waterPreviousReading,
    waterCurrentReading: waterCurrentReading,
  );

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) =>
      inner.createInvoice(request);
}

void main() {
  testWidgets('owner invoice calculates meter consumption from readings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
    final serviceRepository = MockServiceRepository(
      roomRepository: rooms,
      dataSource: MockServiceDataSource(),
    );
    final baseRepository = MockInvoiceCreationRepository(
      roomRepository: rooms,
      serviceRepository: serviceRepository,
    );
    final repository = _UtilityRatesInvoiceRepository(baseRepository);
    final roomCubit = RoomCubit(rooms);
    final invoiceCubit = InvoiceCreationCubit(
      getCatalog: GetInvoiceCreationCatalog(repository),
      createInvoice: CreateInvoice(repository),
      recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
    )..load('property-a');
    addTearDown(roomCubit.close);
    addTearDown(invoiceCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: roomCubit),
          BlocProvider.value(value: invoiceCubit),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const InvoiceCreationPage(
            propertyId: 'property-a',
            initialRoomId: 'room-a101',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final stepTotal = find.byKey(const ValueKey('invoice_creation_step_total'));
    final catalog = invoiceCubit.state.catalog!;
    final room = catalog.rooms.singleWhere(
      (detail) => detail.room.id == 'room-a101',
    );
    final rentCalculator = const InvoiceRentCalculator();
    final selectedPeriod = DateTime(DateTime.now().year, DateTime.now().month);
    final suggestedMethod = rentCalculator.suggestedMethod(
      contractStart: room.contract!.startDate,
      contractEnd: room.contract!.endDate,
      period: selectedPeriod,
    );
    int rentFor(RentCalculationMethod method) => rentCalculator
        .calculate(
          monthlyRent: room.contract!.monthlyRentVnd ?? room.room.rentVnd,
          contractStart: room.contract!.startDate,
          contractEnd: room.contract!.endDate,
          period: selectedPeriod,
          method: method,
        )
        .amount;

    expect(
      tester.widget<Text>(stepTotal).data,
      formatVnd(rentFor(suggestedMethod)),
    );
    expect(find.text('Đã chọn: 0 dịch vụ'), findsNothing);
    expect(find.text('Phương thức tính tiền thuê'), findsOneWidget);
    expect(find.text('Giá thuê tháng theo hợp đồng'), findsOneWidget);
    final continueButton = find.text('Tiếp tục').last;
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(stepTotal).data, '—');
    expect(find.text('Đã chọn: 0 dịch vụ'), findsNothing);
    expect(find.text('Điện nước'), findsNWidgets(2));
    expect(find.text('Chỉ số kỳ trước'), findsNWidgets(2));
    expect(find.text('Chỉ số kỳ này'), findsNWidgets(2));
    final electricityField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ này' &&
          widget.decoration?.suffixText == 'kWh',
    );
    await tester.enterText(electricityField, '112');
    final waterField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ này' &&
          widget.decoration?.suffixText == 'm³',
    );
    await tester.enterText(waterField, '60');
    await tester.pumpAndSettle();
    expect(find.text('Tiêu thụ: 12 kWh'), findsOneWidget);
    expect(find.text('Tiêu thụ: 10 m³'), findsOneWidget);
    expect(find.text('42.000 đ'), findsOneWidget);
    await tester.enterText(waterField, '1');
    await tester.pump();
    expect(
      find.text('Chỉ số mới không được nhỏ hơn chỉ số cũ.'),
      findsOneWidget,
    );
    expect(tester.widget<Text>(stepTotal).data, '—');
    await tester.enterText(waterField, '50');
    await tester.pump();
    expect(find.text('Tiêu thụ: 0 m³'), findsOneWidget);
    await tester.enterText(waterField, '60');
    await tester.pump();
    final previousField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ trước' &&
          widget.decoration?.suffixText == 'kWh',
    );
    await tester.enterText(previousField, '105');
    await tester.pumpAndSettle();
    expect(find.text('Tiêu thụ: 7 kWh'), findsOneWidget);
    expect(find.text('24.500 đ'), findsOneWidget);
    expect(find.text('Tiêu thụ: 7 kWh'), findsOneWidget);
    expect(find.text('24.500 đ'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Chỉ số kỳ này' &&
            widget.controller?.text == '112',
      ),
      findsOneWidget,
    );
    // Empty is a valid editing state: rebuilding for the live amount must not
    // restore the old Firestore value or move focus away from the field.
    await tester.enterText(electricityField, '20');
    await tester.pump();
    expect(
      find.text('Chỉ số mới không được nhỏ hơn chỉ số cũ.'),
      findsOneWidget,
    );
    expect(tester.widget<Text>(stepTotal).data, '—');
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('invoice_creation_continue_button')),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(electricityField, '200');
    await tester.pump();
    expect(tester.widget<TextField>(electricityField).controller!.text, '200');
    await tester.enterText(electricityField, '20');
    await tester.pump();
    expect(tester.widget<TextField>(electricityField).controller!.text, '20');
    await tester.enterText(electricityField, '2');
    await tester.pump();
    expect(tester.widget<TextField>(electricityField).controller!.text, '2');
    await tester.enterText(electricityField, '112');
    await tester.pump();
    final focusedReadingNode = tester.binding.focusManager.primaryFocus;
    await tester.enterText(electricityField, '');
    await tester.pump();
    expect(tester.widget<TextField>(electricityField).controller!.text, '');
    expect(find.text('Vui lòng nhập chỉ số kỳ này.'), findsOneWidget);
    expect(tester.widget<Text>(stepTotal).data, '—');
    expect(tester.binding.focusManager.primaryFocus, same(focusedReadingNode));
    await tester.enterText(electricityField, '250');
    await tester.pump();
    expect(tester.widget<TextField>(electricityField).controller!.text, '250');
    expect(find.text('Tiêu thụ: 145 kWh'), findsOneWidget);
    await tester.enterText(electricityField, '112');
    await tester.pump();
    final utilityTotal = rentFor(suggestedMethod) + 7 * 3500 + 10 * 12000;
    expect(tester.widget<Text>(stepTotal).data, formatVnd(utilityTotal));
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final utilityContinueButton = find.byKey(
      const ValueKey('invoice_creation_continue_button'),
    );
    expect(find.byType(AlertDialog), findsNothing);
    await tester.ensureVisible(utilityContinueButton);
    await tester.tap(utilityContinueButton);
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn: 0 dịch vụ'), findsOneWidget);
    expect(tester.widget<Text>(stepTotal).data, formatVnd(utilityTotal));
    await tester.ensureVisible(find.text('Internet'));
    await tester.tap(find.text('Internet'));
    await tester.pumpAndSettle();
    final serviceTotal = utilityTotal + 100000;
    expect(find.text('Đã chọn: 1 dịch vụ'), findsOneWidget);
    expect(tester.widget<Text>(stepTotal).data, formatVnd(serviceTotal));
    await tester.ensureVisible(find.text('Tiếp tục').last);
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn: 1 dịch vụ'), findsNothing);
    expect(tester.widget<Text>(stepTotal).data, formatVnd(serviceTotal));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'invoice utility modes are chosen per invoice, independent of Room settings',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
      final serviceRepository = MockServiceRepository(
        roomRepository: rooms,
        dataSource: MockServiceDataSource(),
      );
      final invoiceRepository = MockInvoiceCreationRepository(
        roomRepository: rooms,
        serviceRepository: serviceRepository,
      );
      final invoiceCubit = InvoiceCreationCubit(
        getCatalog: GetInvoiceCreationCatalog(invoiceRepository),
        createInvoice: CreateInvoice(invoiceRepository),
        recordUtilityReadings: RecordInvoiceUtilityReadings(invoiceRepository),
      );
      final roomCubit = RoomCubit(rooms);
      addTearDown(invoiceCubit.close);
      addTearDown(roomCubit.close);

      await invoiceCubit.load('property-a');
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: roomCubit),
            BlocProvider.value(value: invoiceCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const InvoiceCreationPage(
              propertyId: 'property-a',
              initialRoomId: 'room-a101',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.text('Chỉ số kỳ này'), findsNWidgets(2));

      final electricityMode = find
          .byType(DropdownButtonFormField<Object>)
          .at(0);
      await tester.tap(electricityMode);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cố định theo phòng').last);
      await tester.pumpAndSettle();
      expect(find.text('Chỉ số kỳ này'), findsOneWidget);

      final waterMode = find.byType(DropdownButtonFormField<Object>).at(1);
      await tester.ensureVisible(waterMode);
      await tester.pumpAndSettle();
      await tester.tap(waterMode);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo đầu người').last);
      await tester.pumpAndSettle();
      expect(find.text('Chỉ số kỳ này'), findsNothing);
      expect(find.text('Số người'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'per-person utilities accept invoice-only prices without Services',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
      final services = MockServiceRepository(
        roomRepository: rooms,
        dataSource: MockServiceDataSource(),
      );
      final repository = MockInvoiceCreationRepository(
        roomRepository: rooms,
        serviceRepository: services,
      );
      final invoiceCubit = InvoiceCreationCubit(
        getCatalog: GetInvoiceCreationCatalog(repository),
        createInvoice: CreateInvoice(repository),
        recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
      );
      final roomCubit = RoomCubit(rooms);
      addTearDown(invoiceCubit.close);
      addTearDown(roomCubit.close);
      await invoiceCubit.load('property-a');

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: roomCubit),
            BlocProvider.value(value: invoiceCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const InvoiceCreationPage(
              propertyId: 'property-a',
              initialRoomId: 'room-a101',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<Object>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo đầu người').first);
      await tester.pumpAndSettle();

      expect(find.text('Đơn giá (đ/người/tháng)'), findsOneWidget);
      expect(find.textContaining('Tạo hoặc áp dụng dịch vụ'), findsNothing);
      final priceField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Đơn giá (đ/người/tháng)',
      );
      await tester.enterText(priceField, '25000');
      await tester.pumpAndSettle();
      expect(find.textContaining('× 25.000 đ'), findsOneWidget);
      expect(find.text('Nhập đơn giá'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invoice selects an existing scoped service without creating one',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
      final serviceData = MockServiceDataSource();
      serviceData.saveService(
        const ServiceItem(
          id: '',
          name: 'Nước theo người',
          billingType: ServiceBillingType.perUse,
          priceVnd: 25000,
          unit: 'người',
          description: 'Tính tiền nước theo số người thuê.',
          status: ServiceStatus.active,
          scopeType: ServiceScopeType.selectedRooms,
          propertyIds: [],
          roomIds: ['room-a101'],
          invoicesCalculated: 0,
        ),
      );
      final serviceRepository = MockServiceRepository(
        roomRepository: rooms,
        dataSource: serviceData,
      );
      final assignments = MockManagerAssignmentRepository(
        roomRepository: rooms,
      );
      final access =
          (await ResolveManagerAccess(assignments)('manager-1')
                  as ManagerAccessGranted)
              .access;
      final scopedServices = ManagerScopedServiceRepository(
        serviceRepository,
        access,
      );
      final mockInvoices = MockInvoiceCreationRepository(
        roomRepository: rooms,
        serviceRepository: scopedServices,
      );
      final invoiceRepository = ManagerInvoiceCreationRepository(
        inner: _UtilityRatesInvoiceRepository(
          mockInvoices,
          confirmedMeters: true,
        ),
        access: access,
      );
      final invoiceCubit = InvoiceCreationCubit(
        getCatalog: GetInvoiceCreationCatalog(invoiceRepository),
        createInvoice: CreateInvoice(invoiceRepository),
        recordUtilityReadings: RecordInvoiceUtilityReadings(invoiceRepository),
      )..load(access.propertyId);
      addTearDown(invoiceCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BlocProvider.value(
            value: invoiceCubit,
            child: InvoiceCreationPage(
              access: access,
              propertyId: access.propertyId,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'initial page');

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('A101').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.text('Điện nước'), findsNWidgets(2));
      final managerElectricityField = find.byKey(
        const ValueKey('InvoiceChargeType.electricity-current-reading'),
      );
      expect(tester.widget<TextField>(managerElectricityField).enabled, isTrue);
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.text('Thêm dịch vụ'), findsNothing);
      expect(find.text('Internet'), findsOneWidget);
      await tester.tap(find.text('Internet'));
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn: 1 dịch vụ'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'existing service choice');
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hóa đơn tháng'), findsOneWidget);

      tester.view.physicalSize = const Size(320, 700);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: invoiceCubit,
            child: InvoiceCreationPage(
              access: access,
              propertyId: access.propertyId,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final compactException = tester.takeException();
      expect(
        compactException,
        isNull,
        reason: 'compact light theme: $compactException',
      );
    },
  );

  testWidgets('manager without utility permission cannot edit meter readings', (
    tester,
  ) async {
    final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
    final services = MockServiceRepository(
      roomRepository: rooms,
      dataSource: MockServiceDataSource(),
    );
    final assignment = ManagerAssignment(
      id: 'manager-bills-only',
      ownerId: 'demo-owner',
      fullName: 'Bills Manager',
      email: 'bills@example.test',
      phone: '0900000000',
      propertyId: 'property-a',
      propertyIds: {'property-a'},
      permissions: {ManagerPermission.rooms, ManagerPermission.bills},
      status: ManagerStatus.active,
      createdAt: DateTime(2026),
    );
    final access = ManagerAccess(assignment: assignment, propertyName: 'TQB');
    final inner = MockInvoiceCreationRepository(
      roomRepository: rooms,
      serviceRepository: services,
    );
    final repository = _UtilityRatesInvoiceRepository(
      inner,
      confirmedMeters: true,
    );
    final cubit = InvoiceCreationCubit(
      getCatalog: GetInvoiceCreationCatalog(repository),
      createInvoice: CreateInvoice(repository),
      recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
    );
    await cubit.load('property-a');
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: cubit,
          child: InvoiceCreationPage(
            propertyId: 'property-a',
            initialRoomId: 'room-a101',
            access: access,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.catalog, isNotNull, reason: cubit.state.errorMessage);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    final electricityField = find.byKey(
      const ValueKey('InvoiceChargeType.electricity-current-reading'),
    );
    expect(tester.widget<TextField>(electricityField).enabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('step 3 adds editable one-off surcharge and owner discount', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final rooms = MockRoomRepository(dataSource: MockRoomDataSource());
    final services = MockServiceRepository(
      roomRepository: rooms,
      dataSource: MockServiceDataSource(),
    );
    final repository = _UtilityRatesInvoiceRepository(
      MockInvoiceCreationRepository(
        roomRepository: rooms,
        serviceRepository: services,
      ),
      confirmedMeters: true,
    );
    final invoiceCubit = InvoiceCreationCubit(
      getCatalog: GetInvoiceCreationCatalog(repository),
      createInvoice: CreateInvoice(repository),
      recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
    );
    final roomCubit = RoomCubit(rooms);
    addTearDown(invoiceCubit.close);
    addTearDown(roomCubit.close);
    await invoiceCubit.load('property-a');

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: roomCubit),
          BlocProvider.value(value: invoiceCubit),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const InvoiceCreationPage(
            propertyId: 'property-a',
            initialRoomId: 'room-a101',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final continueButton = find.byKey(
      const ValueKey('invoice_creation_continue_button'),
    );
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(find.text('Chọn dịch vụ áp dụng'), findsOneWidget);

    final room = invoiceCubit.state.catalog!.rooms.singleWhere(
      (item) => item.room.id == 'room-a101',
    );
    final baseTotal = room.contract!.monthlyRentVnd ?? room.room.rentVnd;
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('invoice_creation_step_total')),
          )
          .data,
      formatVnd(baseTotal),
    );

    final addButton = find.byKey(const ValueKey('invoice_add_charge_button'));
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phụ phí phát sinh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Phí vệ sinh');
    await tester.enterText(find.byType(TextField).last, '100000');
    await tester.tap(find.text('Lưu khoản tiền'));
    await tester.pumpAndSettle();
    expect(find.text('Phụ phí · Phí vệ sinh'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('invoice_creation_step_total')),
          )
          .data,
      formatVnd(baseTotal + 100000),
    );

    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giảm giá'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Hỗ trợ tiền thuê');
    await tester.enterText(find.byType(TextField).last, '300000');
    await tester.tap(find.text('Lưu khoản tiền'));
    await tester.pumpAndSettle();
    expect(find.text('Giảm giá · Hỗ trợ tiền thuê'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('invoice_creation_step_total')),
          )
          .data,
      formatVnd(baseTotal - 200000),
    );
    expect(tester.takeException(), isNull);
  });
}
