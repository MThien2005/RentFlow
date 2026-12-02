import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import 'package:rentflow/features/bill/data/repositories/mock_invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/usecases/invoice_creation_usecases.dart';
import 'package:rentflow/features/bill/presentation/bloc/invoice_creation_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/invoice_creation_page.dart';
import 'package:rentflow/features/manager/bill/data/manager_invoice_creation_repository.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/manager/dashboard/domain/usecases/resolve_manager_access.dart';
import 'package:rentflow/features/manager/service/data/manager_scoped_service_repository.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/service/data/datasources/mock_service_data_source.dart';
import 'package:rentflow/features/service/data/repositories/mock_service_repository.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';
import 'package:rentflow/features/service/domain/usecases/get_service_catalog.dart';
import 'package:rentflow/features/service/domain/usecases/save_service.dart';
import 'package:rentflow/features/service/domain/usecases/set_service_status.dart';
import 'package:rentflow/features/service/presentation/bloc/service_cubit.dart';
import 'package:rentflow/features/service/presentation/pages/add_service_page.dart';
import 'package:rentflow/features/service/presentation/pages/service_scope_page.dart';

void main() {
  testWidgets(
    'adding a scoped service returns to invoice without losing selections or quantities',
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
        inner: mockInvoices,
        rooms: rooms,
        access: access,
      );
      final invoiceCubit = InvoiceCreationCubit(
        getCatalog: GetInvoiceCreationCatalog(invoiceRepository),
        createInvoice: CreateInvoice(invoiceRepository),
      )..load(access.propertyId);
      addTearDown(invoiceCubit.close);

      final serviceCubits = <ServiceCubit>[];
      ServiceCubit createServiceCubit() {
        final cubit = ServiceCubit(
          getCatalog: GetServiceCatalog(scopedServices),
          saveService: SaveService(scopedServices),
          setStatus: SetServiceStatus(scopedServices),
        )..load();
        serviceCubits.add(cubit);
        return cubit;
      }

      addTearDown(() async {
        for (final cubit in serviceCubits) {
          await cubit.close();
        }
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BlocProvider.value(
            value: invoiceCubit,
            child: InvoiceCreationPage(
              access: access,
              propertyId: access.propertyId,
              serviceAddRoute: AppRoutes.managerServiceAdd,
            ),
          ),
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.managerServiceAdd) {
              return MaterialPageRoute<ServiceItem?>(
                settings: settings,
                builder: (_) => BlocProvider.value(
                  value: createServiceCubit(),
                  child: AddServicePage(
                    scopeRoute: AppRoutes.managerServiceScope,
                    returnServiceToCaller: true,
                    initialRoomId:
                        (settings.arguments! as AddServicePageArguments)
                            .initialRoomId,
                  ),
                ),
              );
            }
            if (settings.name == AppRoutes.managerServiceScope) {
              final arguments =
                  settings.arguments! as ServiceScopePageArguments;
              return MaterialPageRoute<ServiceItem?>(
                settings: settings,
                builder: (_) => BlocProvider.value(
                  value: createServiceCubit(),
                  child: ServiceScopePage(
                    draft: arguments.draft,
                    initialRoomId: arguments.initialRoomId,
                    returnToCaller: arguments.returnToCaller,
                    allowedScopes: arguments.allowedScopes,
                  ),
                ),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'initial page');

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('A101').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'room selection');
      await tester.tap(find.text('Điện'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'quantity step');

      final quantityField = find.byType(TextField);
      await tester.enterText(quantityField, '12');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'return to services');
      await tester.tap(find.text('Thêm dịch vụ'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'open service form');

      await tester.enterText(find.byType(TextFormField).at(0), 'Bãi xe');
      await tester.enterText(find.byType(TextFormField).at(1), '50.000');
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'service scope');
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'return from service scope',
      );

      expect(find.text('Bãi xe'), findsOneWidget);
      expect(find.text('Vừa thêm · chưa chọn vào hóa đơn'), findsOneWidget);
      expect(find.text('Đã chọn: 1 dịch vụ'), findsOneWidget);

      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '12',
      );
      expect(tester.takeException(), isNull, reason: 'quantity restored');

      tester.view.physicalSize = const Size(320, 700);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: invoiceCubit,
            child: InvoiceCreationPage(
              access: access,
              propertyId: access.propertyId,
              serviceAddRoute: AppRoutes.managerServiceAdd,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'compact light theme');
    },
  );
}
