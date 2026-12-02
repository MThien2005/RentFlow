import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/assignment/domain/entities/manager_assignment.dart';
import '../../features/auth/domain/entities/auth_user.dart';
import '../../features/auth/presentation/bloc/auth_cubit.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/bill/domain/repositories/owner_bill_repository.dart';
import '../../features/bill/domain/usecases/owner_bill_usecases.dart';
import '../../features/bill/data/repositories/mock_invoice_creation_repository.dart';
import '../../features/bill/domain/usecases/invoice_creation_usecases.dart';
import '../../features/bill/presentation/bloc/owner_bill_detail_cubit.dart';
import '../../features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import '../../features/bill/presentation/bloc/invoice_creation_cubit.dart';
import '../../features/bill/presentation/pages/owner_bill_detail_page.dart';
import '../../features/bill/presentation/pages/owner_bill_list_page.dart';
import '../../features/bill/presentation/pages/invoice_creation_page.dart';
import '../../features/contract/domain/repositories/owner_contract_repository.dart';
import '../../features/contract/domain/usecases/owner_contract_usecases.dart';
import '../../features/contract/presentation/bloc/owner_contract_detail_cubit.dart';
import '../../features/contract/presentation/bloc/owner_contract_list_cubit.dart';
import '../../features/contract/presentation/pages/owner_contract_detail_page.dart';
import '../../features/contract/presentation/pages/owner_contract_list_page.dart';
import '../../features/maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../../features/maintenance/domain/usecases/owner_maintenance_usecases.dart';
import '../../features/maintenance/presentation/bloc/owner_maintenance_detail_cubit.dart';
import '../../features/maintenance/presentation/bloc/owner_maintenance_list_cubit.dart';
import '../../features/maintenance/presentation/pages/owner_maintenance_detail_page.dart';
import '../../features/maintenance/presentation/pages/owner_maintenance_list_page.dart';
import '../../features/manager/account/presentation/pages/manager_account_page.dart';
import '../../features/manager/bill/data/manager_bill_repository.dart';
import '../../features/manager/contract/data/manager_contract_repository.dart';
import '../../features/manager/dashboard/domain/entities/manager_access.dart';
import '../../features/manager/dashboard/domain/usecases/get_manager_overview.dart';
import '../../features/manager/dashboard/presentation/bloc/manager_overview_cubit.dart';
import '../../features/manager/dashboard/presentation/pages/manager_dashboard_page.dart';
import '../../features/manager/dashboard/presentation/widgets/manager_shell_widgets.dart';
import '../../features/manager/maintenance/data/manager_maintenance_repository.dart';
import '../../features/manager/notification/presentation/pages/manager_notification_page.dart';
import '../../features/manager/renter/data/manager_renter_repository.dart';
import '../../features/manager/renter/presentation/pages/manager_renter_list_page.dart';
import '../../features/manager/room/data/manager_scoped_room_repository.dart';
import '../../features/manager/room/presentation/bloc/manager_room_cubit.dart';
import '../../features/manager/room/presentation/pages/manager_room_detail_page.dart';
import '../../features/manager/room/presentation/pages/manager_room_list_page.dart';
import '../../features/manager/bill/data/manager_invoice_creation_repository.dart';
import '../../features/manager/service/data/manager_scoped_service_repository.dart';
import '../../features/renter/domain/repositories/renter_repository.dart';
import '../../features/renter/domain/usecases/get_renter_detail.dart';
import '../../features/renter/domain/usecases/get_renter_directory.dart';
import '../../features/renter/presentation/bloc/renter_detail_cubit.dart';
import '../../features/renter/presentation/bloc/renter_list_cubit.dart';
import '../../features/renter/presentation/pages/renter_detail_page.dart';
import '../../features/room/domain/repositories/room_repository.dart';
import '../../features/service/domain/repositories/service_repository.dart';
import '../../features/service/domain/entities/service_records.dart';
import '../../features/service/domain/usecases/get_service_catalog.dart';
import '../../features/service/domain/usecases/save_service.dart';
import '../../features/service/domain/usecases/set_service_status.dart';
import '../../features/service/presentation/bloc/service_cubit.dart';
import '../../features/service/presentation/pages/add_service_page.dart';
import '../../features/service/presentation/pages/service_scope_page.dart';
import 'app_routes.dart';

/// Routes of the Manager app. Every page re-resolves the Manager's assignment
/// and only then builds repositories scoped to the assigned property.
class ManagerRouter {
  const ManagerRouter(this.authCubit);

  final AuthCubit authCubit;

  static bool handles(String? name) => name?.startsWith('/manager/') ?? false;

  Route<dynamic> generate(RouteSettings settings) {
    final user = authCubit.currentUser;
    if (user?.role != UserRole.manager) {
      return _route(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }
    final id = settings.arguments is String
        ? settings.arguments! as String
        : '';
    return switch (settings.name) {
      AppRoutes.managerHome => _gated(
        settings,
        user!,
        null,
        (_, access) =>
            _overview(access, ManagerDashboardPage(user: user, access: access)),
      ),
      AppRoutes.managerNotifications => _gated(
        settings,
        user!,
        null,
        (_, access) => _overview(access, const ManagerNotificationPage()),
      ),
      AppRoutes.managerAccount => _gated(
        settings,
        user!,
        null,
        (context, access) => ManagerAccountPage(
          user: user,
          access: access,
          onSignOut: () => _signOut(context),
        ),
      ),
      AppRoutes.managerRooms => _gated(
        settings,
        user!,
        ManagerPermission.rooms,
        (context, access) => BlocProvider(
          create: (context) =>
              ManagerRoomCubit(_rooms(context, access))..load(),
          child: ManagerRoomListPage(propertyName: access.propertyName),
        ),
      ),
      AppRoutes.managerRoomDetail => _gated(
        settings,
        user!,
        ManagerPermission.rooms,
        (context, access) => BlocProvider(
          create: (context) =>
              ManagerRoomDetailCubit(_rooms(context, access))..load(id),
          child: ManagerRoomDetailPage(roomId: id, access: access),
        ),
      ),
      AppRoutes.managerRenters => _gated(
        settings,
        user!,
        ManagerPermission.tenants,
        (context, access) => BlocProvider(
          create: (context) =>
              RenterListCubit(GetRenterDirectory(_renters(context, access)))
                ..load(),
          child: const ManagerRenterListPage(),
        ),
      ),
      AppRoutes.managerRenterDetail => _gated(
        settings,
        user!,
        ManagerPermission.tenants,
        (context, access) => BlocProvider(
          create: (context) =>
              RenterDetailCubit(GetRenterDetail(_renters(context, access)))
                ..load(id),
          child: RenterDetailPage(renterId: id, canEdit: false),
        ),
      ),
      AppRoutes.managerContracts => _gated(
        settings,
        user!,
        ManagerPermission.contracts,
        (context, access) => BlocProvider(
          create: (context) => OwnerContractListCubit(
            GetOwnerContracts(
              ManagerContractRepository(
                context.read<OwnerContractRepository>(),
                access,
              ),
            ),
          )..load(),
          child: const OwnerContractListPage(
            bottomNavigationBar: ManagerBottomNavigation(selectedIndex: 0),
            detailRoute: AppRoutes.managerContractDetail,
          ),
        ),
      ),
      AppRoutes.managerContractDetail => _gated(
        settings,
        user!,
        ManagerPermission.contracts,
        (context, access) => BlocProvider(
          create: (context) => OwnerContractDetailCubit(
            GetOwnerContract(
              ManagerContractRepository(
                context.read<OwnerContractRepository>(),
                access,
              ),
            ),
            id,
          )..load(),
          child: const OwnerContractDetailPage(),
        ),
      ),
      AppRoutes.managerBills => _gated(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) => BlocProvider(
          create: (context) => OwnerBillListCubit(
            GetOwnerBills(
              ManagerBillRepository(
                context.read<OwnerBillRepository>(),
                access,
              ),
            ),
          )..load(),
          child: const OwnerBillListPage(
            bottomNavigationBar: ManagerBottomNavigation(selectedIndex: 0),
            detailRoute: AppRoutes.managerBillDetail,
            createRoute: AppRoutes.managerBillCreate,
          ),
        ),
      ),
      AppRoutes.managerBillCreate => _gated<bool>(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) => BlocProvider(
          create: (context) {
            final mockRepository = MockInvoiceCreationRepository(
              roomRepository: context.read<RoomRepository>(),
              serviceRepository: _services(context, access),
            );
            final repository = ManagerInvoiceCreationRepository(
              inner: mockRepository,
              rooms: context.read<RoomRepository>(),
              access: access,
            );
            return InvoiceCreationCubit(
              getCatalog: GetInvoiceCreationCatalog(repository),
              createInvoice: CreateInvoice(repository),
            )..load(access.propertyId);
          },
          child: InvoiceCreationPage(
            access: access,
            propertyId: access.propertyId,
            serviceAddRoute: AppRoutes.managerServiceAdd,
          ),
        ),
      ),
      AppRoutes.managerServiceAdd => _gated<ServiceItem?>(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) => BlocProvider(
          create: (context) => _serviceCubit(context, access),
          child: AddServicePage(
            scopeRoute: AppRoutes.managerServiceScope,
            returnServiceToCaller:
                settings.arguments is AddServicePageArguments,
            initialRoomId: settings.arguments is AddServicePageArguments
                ? (settings.arguments! as AddServicePageArguments).initialRoomId
                : null,
            allowedScopes: settings.arguments is AddServicePageArguments
                ? (settings.arguments! as AddServicePageArguments).allowedScopes
                : ServiceScopeType.values,
          ),
        ),
      ),
      AppRoutes.managerServiceScope => _gated<ServiceItem?>(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) {
          final arguments = settings.arguments;
          if (arguments is! ServiceScopePageArguments) {
            return const _InvalidManagerRoutePage();
          }
          return BlocProvider(
            create: (context) => _serviceCubit(context, access),
            child: ServiceScopePage(
              draft: arguments.draft,
              initialRoomId: arguments.initialRoomId,
              returnToCaller: arguments.returnToCaller,
              allowedScopes: arguments.allowedScopes,
            ),
          );
        },
      ),
      AppRoutes.managerBillDetail => _gated(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) => BlocProvider(
          create: (context) {
            final repository = ManagerBillRepository(
              context.read<OwnerBillRepository>(),
              access,
            );
            return OwnerBillDetailCubit(
              getBill: GetOwnerBill(repository),
              markPaid: MarkOwnerBillPaid(repository),
              invoiceId: id,
            )..load();
          },
          child: const OwnerBillDetailPage(),
        ),
      ),
      AppRoutes.managerMaintenance => _gated(
        settings,
        user!,
        ManagerPermission.maintenance,
        (context, access) => BlocProvider(
          create: (context) => OwnerMaintenanceListCubit(
            GetOwnerRepairs(
              ManagerMaintenanceRepository(
                context.read<OwnerMaintenanceRepository>(),
                access,
              ),
            ),
          )..load(),
          child: const OwnerMaintenanceListPage(
            bottomNavigationBar: ManagerBottomNavigation(selectedIndex: 0),
            detailRoute: AppRoutes.managerMaintenanceDetail,
          ),
        ),
      ),
      AppRoutes.managerMaintenanceDetail => _gated(
        settings,
        user!,
        ManagerPermission.maintenance,
        (context, access) => BlocProvider(
          create: (context) {
            final repository = ManagerMaintenanceRepository(
              context.read<OwnerMaintenanceRepository>(),
              access,
            );
            return OwnerMaintenanceDetailCubit(
              getRepair: GetOwnerRepair(repository),
              updateStatus: UpdateOwnerRepairStatus(repository),
              requestId: id,
            )..load();
          },
          child: const OwnerMaintenanceDetailPage(),
        ),
      ),
      _ => _gated(
        settings,
        user!,
        null,
        (_, access) =>
            _overview(access, ManagerDashboardPage(user: user, access: access)),
      ),
    };
  }

  ManagerScopedRoomRepository _rooms(
    BuildContext context,
    ManagerAccess access,
  ) => ManagerScopedRoomRepository(context.read<RoomRepository>(), access);

  ManagerScopedServiceRepository _services(
    BuildContext context,
    ManagerAccess access,
  ) =>
      ManagerScopedServiceRepository(context.read<ServiceRepository>(), access);

  ServiceCubit _serviceCubit(BuildContext context, ManagerAccess access) {
    final repository = _services(context, access);
    return ServiceCubit(
      getCatalog: GetServiceCatalog(repository),
      saveService: SaveService(repository),
      setStatus: SetServiceStatus(repository),
    )..load();
  }

  ManagerRenterRepository _renters(
    BuildContext context,
    ManagerAccess access,
  ) => ManagerRenterRepository(context.read<RenterRepository>(), access);

  Widget _overview(ManagerAccess access, Widget child) => Builder(
    builder: (context) => BlocProvider(
      create: (context) => ManagerOverviewCubit(
        GetManagerOverview(
          access: access,
          rooms: _rooms(context, access),
          bills: ManagerBillRepository(
            context.read<OwnerBillRepository>(),
            access,
          ),
          contracts: ManagerContractRepository(
            context.read<OwnerContractRepository>(),
            access,
          ),
          maintenance: ManagerMaintenanceRepository(
            context.read<OwnerMaintenanceRepository>(),
            access,
          ),
        ),
      )..load(),
      child: child,
    ),
  );

  Future<void> _signOut(BuildContext context) async {
    final navigator = Navigator.of(context);
    await authCubit.signOut();
    navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  }

  Route<T> _gated<T>(
    RouteSettings settings,
    AuthUser user,
    ManagerPermission? permission,
    Widget Function(BuildContext context, ManagerAccess access) builder,
  ) => _route<T>(
    settings,
    (context) => ManagerGate(
      managerId: user.id,
      permission: permission,
      onSignOut: () => _signOut(context),
      builder: builder,
    ),
  );

  Route<T> _route<T>(RouteSettings settings, WidgetBuilder builder) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoPageRoute<T>(settings: settings, builder: builder);
    }
    return MaterialPageRoute<T>(settings: settings, builder: builder);
  }
}

class _InvalidManagerRoutePage extends StatelessWidget {
  const _InvalidManagerRoutePage();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Text('Không thể mở bước tạo dịch vụ. Hãy quay lại.')),
  );
}
