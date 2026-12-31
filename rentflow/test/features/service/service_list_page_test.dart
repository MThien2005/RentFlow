import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/service/data/repositories/mock_service_repository.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';
import 'package:rentflow/features/service/domain/usecases/get_service_catalog.dart';
import 'package:rentflow/features/service/domain/usecases/save_service.dart';
import 'package:rentflow/features/service/domain/usecases/set_service_status.dart';
import 'package:rentflow/features/service/domain/usecases/remove_or_archive_service.dart';
import 'package:rentflow/features/service/presentation/bloc/service_cubit.dart';
import 'package:rentflow/features/service/presentation/pages/service_list_page.dart';
import 'package:rentflow/features/service/presentation/pages/service_scope_page.dart';

void main() {
  testWidgets('service list filters mock services by status', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cubit = _createServiceCubit();
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(value: cubit, child: const ServiceListPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.text('Dịch vụ'),
      ),
      findsOneWidget,
    );
    expect(find.text('Tất cả (4)'), findsOneWidget);
    expect(find.text('Đang áp dụng (3)'), findsOneWidget);

    final pauseTab = tester.getRect(find.text('Tạm dừng (1)'));
    expect(pauseTab.left, greaterThanOrEqualTo(0));
    expect(pauseTab.right, lessThanOrEqualTo(390));
    await tester.tap(find.text('Tạm dừng (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Vệ sinh'), findsOneWidget);
    expect(find.text('Điện'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider.value(value: cubit, child: const ServiceListPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('scope step fits a compact phone and validates room selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cubit = _createServiceCubit();
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceScopePage(
            draft: ServiceDraft(
              name: 'Internet',
              billingType: ServiceBillingType.fixedPerRoom,
              priceVnd: 100000,
              unit: 'tháng',
              description: '',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();

    expect(find.text('Chọn ít nhất một phòng.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

ServiceCubit _createServiceCubit() {
  final roomRepository = MockRoomRepository(dataSource: MockRoomDataSource());
  final serviceRepository = MockServiceRepository(
    roomRepository: roomRepository,
  );
  return ServiceCubit(
    getCatalog: GetServiceCatalog(serviceRepository),
    saveService: SaveService(serviceRepository),
    setStatus: SetServiceStatus(serviceRepository),
    removeService: RemoveOrArchiveService(serviceRepository),
  );
}
