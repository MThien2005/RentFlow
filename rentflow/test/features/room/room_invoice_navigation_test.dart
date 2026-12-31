import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/room/presentation/pages/room_detail_page.dart';

void main() {
  testWidgets('room detail quick action opens the invoice wizard route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cubit = RoomCubit(
      MockRoomRepository(dataSource: _EligibleRoomDataSource()),
    );
    addTearDown(cubit.close);
    InvoiceCreationRouteArguments? receivedArguments;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: cubit,
          child: const RoomDetailPage(roomId: 'room-a101'),
        ),
        onGenerateRoute: (settings) {
          if (settings.name != AppRoutes.billCreate) return null;
          receivedArguments =
              settings.arguments! as InvoiceCreationRouteArguments;
          return MaterialPageRoute<String>(
            settings: settings,
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop('invoice-a101'),
                  child: const Text('Wizard hóa đơn'),
                ),
              ),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chỉnh sửa'), findsOneWidget);

    await tester.tap(find.text('Tạo hóa đơn'));
    await tester.pumpAndSettle();

    expect(find.text('Wizard hóa đơn'), findsOneWidget);
    expect(find.text('Tạo hóa đơn phòng?'), findsNothing);
    expect(receivedArguments?.roomId, 'room-a101');
    expect(receivedArguments?.propertyId, 'property-a');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'room detail explains that a room without a Tenant cannot be billed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final cubit = RoomCubit(
        MockRoomRepository(dataSource: _NoTenantRoomDataSource()),
      );
      addTearDown(cubit.close);
      var invoiceRouteOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BlocProvider.value(
            value: cubit,
            child: const RoomDetailPage(roomId: 'room-a101'),
          ),
          onGenerateRoute: (settings) {
            if (settings.name != AppRoutes.billCreate) return null;
            invoiceRouteOpened = true;
            return MaterialPageRoute<String>(
              builder: (_) => const Scaffold(body: Text('Wizard hóa đơn')),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tạo hóa đơn'));
      await tester.pumpAndSettle();

      expect(invoiceRouteOpened, isFalse);
      expect(
        find.text('Phòng chưa có hồ sơ người thuê; không thể tạo hóa đơn.'),
        findsOneWidget,
      );
    },
  );
}

class _EligibleRoomDataSource extends MockRoomDataSource {
  @override
  RoomDetail? getRoomDetail(String roomId) {
    final detail = super.getRoomDetail(roomId);
    if (detail == null || roomId != 'room-a101') return detail;
    return RoomDetail(
      room: detail.room,
      property: detail.property,
      tenant: detail.tenant,
      contract: ContractRecord(
        id: 'contract-a101',
        roomId: roomId,
        tenantId: detail.tenant!.id,
        startDate: DateTime(DateTime.now().year, DateTime.now().month, 1),
        endDate: DateTime(DateTime.now().year, DateTime.now().month + 1, 0),
        depositVnd: 0,
        monthlyRentVnd: detail.room.rentVnd,
      ),
      invoices: const [],
      utilityReadings: detail.utilityReadings,
      repairRequests: detail.repairRequests,
      businessDataAvailable: true,
      utilityReadingsAvailable: detail.utilityReadingsAvailable,
      tenancyDataAvailable: true,
    );
  }
}

class _NoTenantRoomDataSource extends MockRoomDataSource {
  @override
  RoomDetail? getRoomDetail(String roomId) {
    final detail = super.getRoomDetail(roomId);
    if (detail == null || roomId != 'room-a101') return detail;
    final now = DateTime.now();
    return RoomDetail(
      room: detail.room.copyWith(
        status: RoomStatus.occupied,
        clearTenant: true,
      ),
      property: detail.property,
      tenant: null,
      contract: ContractRecord(
        id: 'contract-a101',
        roomId: roomId,
        tenantId: 'missing-tenant-profile',
        startDate: DateTime(now.year, now.month, 1),
        endDate: DateTime(now.year, now.month + 1, 0),
        depositVnd: 0,
        monthlyRentVnd: detail.room.rentVnd,
      ),
      invoices: const [],
      utilityReadings: detail.utilityReadings,
      repairRequests: detail.repairRequests,
      businessDataAvailable: true,
      utilityReadingsAvailable: detail.utilityReadingsAvailable,
      tenancyDataAvailable: true,
    );
  }
}
