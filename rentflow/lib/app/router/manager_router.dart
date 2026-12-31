import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/network/firebase_environment.dart';
import '../../features/assignment/domain/entities/manager_assignment.dart';
import '../../features/assignment/domain/usecases/manager_usecases.dart';
import '../../features/auth/domain/entities/auth_user.dart';
import '../../features/auth/presentation/bloc/auth_cubit.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/bill/domain/repositories/owner_bill_repository.dart';
import '../../features/bill/domain/entities/invoice_creation.dart';
import '../../features/bill/domain/usecases/owner_bill_usecases.dart';
import '../../features/bill/domain/usecases/invoice_creation_usecases.dart';
import '../../features/bill/presentation/bloc/invoice_creation_cubit.dart';
import '../../features/bill/presentation/pages/invoice_creation_page.dart';
import '../../features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import '../../features/bill/data/datasources/billing_api_data_source.dart';
import '../../features/bill/presentation/bloc/owner_bill_detail_cubit.dart';
import '../../features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import '../../features/bill/presentation/pages/owner_bill_detail_page.dart';
import '../../features/bill/presentation/pages/owner_bill_list_page.dart';
import '../../features/contract/domain/repositories/owner_contract_repository.dart';
import '../../features/contract/data/repositories/mock_owner_contract_repository.dart';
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
import '../../features/manager/bill/data/manager_invoice_creation_repository.dart';
import '../../features/manager/contract/data/manager_contract_repository.dart';
import '../../features/manager/dashboard/domain/entities/manager_access.dart';
import '../../features/manager/dashboard/domain/usecases/get_manager_overview.dart';
import '../../features/manager/dashboard/presentation/bloc/manager_overview_cubit.dart';
import '../../features/manager/dashboard/presentation/pages/manager_dashboard_page.dart';
import '../../features/dashboard_owner/presentation/pages/other_functions_page.dart';
import '../../features/manager/dashboard/presentation/widgets/manager_shell_widgets.dart';
import '../../features/manager/maintenance/data/manager_maintenance_repository.dart';
import '../../features/manager/notification/presentation/pages/manager_notification_page.dart';
import '../../features/manager/renter/data/manager_renter_repository.dart';
import '../../features/manager/renter/presentation/pages/manager_renter_list_page.dart';
import '../../features/manager/room/data/manager_scoped_room_repository.dart';
import '../../features/manager/room/presentation/bloc/manager_room_cubit.dart';
import '../../features/manager/room/presentation/pages/manager_room_detail_page.dart';
import '../../features/manager/room/presentation/pages/manager_room_list_page.dart';
import '../../features/manager/service/data/manager_scoped_service_repository.dart';
import '../../features/renter/domain/repositories/renter_repository.dart';
import '../../features/renter/data/repositories/firestore_renter_repository.dart';
import '../../features/renter/domain/usecases/get_renter_detail.dart';
import '../../features/renter/domain/usecases/get_renter_directory.dart';
import '../../features/renter/presentation/bloc/renter_detail_cubit.dart';
import '../../features/renter/presentation/bloc/renter_list_cubit.dart';
import '../../features/renter/presentation/pages/renter_detail_page.dart';
import '../../features/room/domain/repositories/room_repository.dart';
import '../../features/room/data/datasources/firestore_room_data_source.dart';
import '../../features/room/data/datasources/room_contract_rent_api_data_source.dart';
import '../../features/manager/room/data/firestore_manager_room_repository.dart';
import '../../features/lifecycle/data/lifecycle_api_data_source.dart';
import '../../features/manager/room/domain/repositories/manager_room_repository.dart';
import '../../features/service/domain/repositories/service_repository.dart';
import '../../features/service/domain/entities/service_records.dart';
import '../../features/service/domain/usecases/get_service_catalog.dart';
import '../../features/service/domain/usecases/save_service.dart';
import '../../features/service/domain/usecases/set_service_status.dart';
import '../../features/service/domain/usecases/remove_or_archive_service.dart';
import '../../features/service/presentation/bloc/service_cubit.dart';
import '../../features/service/presentation/pages/add_service_page.dart';
import '../../features/service/presentation/pages/service_scope_page.dart';
import '../../features/service/presentation/pages/service_list_page.dart';
import '../../features/service/presentation/pages/service_detail_page.dart';
import '../../features/service/presentation/pages/edit_service_page.dart';
import '../../features/service/data/datasources/firestore_service_data_source.dart';
import '../../features/service/data/repositories/firestore_service_repository.dart';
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
          onUpdateProfile: (fullName, phone) => UpdateOwnManagerProfile(
            context.read(),
          )(managerId: user.id, fullName: fullName, phone: phone),
          onChangePassword: (currentPassword, newPassword) => context
              .read<AuthCubit>()
              .changePassword(currentPassword, newPassword),
        ),
      ),
      AppRoutes.managerMore => _gated(
        settings,
        user!,
        null,
        (_, access) => OtherFunctionsPage(
          managerMode: true,
          managerPermissions: access.assignment.permissions
              .map((permission) => permission.name)
              .toSet(),
          bottomNavigation: const ManagerBottomNavigation(selectedIndex: 4),
        ),
      ),
      AppRoutes.managerRooms => _gated(
        settings,
        user!,
        null,
        (context, access) => BlocProvider(
          create: (context) =>
              ManagerRoomCubit(_rooms(context, access))..load(),
          child: ManagerRoomListPage(propertyName: access.propertyName),
        ),
      ),
      AppRoutes.managerRoomDetail => _gated(
        settings,
        user!,
        null,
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
                _contracts(context),
                access,
                rooms: _rooms(context, access),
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
                _contracts(context),
                access,
                rooms: _rooms(context, access),
              ),
            ),
            id,
          )..load(),
          child: const OwnerContractDetailPage(canTerminate: false),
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
                rooms: _rooms(context, access),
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
      AppRoutes.managerBillCreate => _gated<String>(
        settings,
        user!,
        ManagerPermission.bills,
        (context, access) {
          final arguments = settings.arguments;
          if (arguments is! InvoiceCreationRouteArguments) {
            return const _InvalidManagerRoutePage();
          }
          if (!access.owns(arguments.propertyId)) {
            return const _InvalidManagerRoutePage();
          }
          final firestore = FirebaseFirestore.instanceFor(
            app: FirebaseEnvironment.app,
          );
          final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
          final operationContext = access.operationContext(
            access.assignment.id,
          );
          final roomSource = FirestoreRoomDataSource(
            firestore,
            auth,
            operationContext: operationContext,
          );
          final invoiceRepository = ManagerInvoiceCreationRepository(
            access: access,
            inner: FirestoreOwnerInvoiceRepository(
              firestore,
              auth,
              roomSource,
              operationContext: operationContext,
              billingApi: BillingApiDataSource(
                auth: auth,
                baseUrl: FirebaseEnvironment.apiBaseUrl,
              ),
            ),
          );
          return BlocProvider(
            create: (_) => InvoiceCreationCubit(
              getCatalog: GetInvoiceCreationCatalog(invoiceRepository),
              createInvoice: CreateInvoice(invoiceRepository),
              recordUtilityReadings: RecordInvoiceUtilityReadings(
                invoiceRepository,
              ),
            )..load(arguments.propertyId),
            child: InvoiceCreationPage(
              propertyId: arguments.propertyId,
              initialRoomId: arguments.roomId,
              access: access,
            ),
          );
        },
      ),
      AppRoutes.managerServiceAdd => _gated<ServiceItem?>(
        settings,
        user!,
        ManagerPermission.services,
        (context, access) => BlocProvider(
          create: (context) => _serviceCubit(context, access),
          child: AddServicePage(
            scopeRoute: AppRoutes.managerServiceScope,
            returnServiceToCaller: true,
            initialRoomId: settings.arguments is AddServicePageArguments
                ? (settings.arguments! as AddServicePageArguments).initialRoomId
                : null,
            allowedScopes: settings.arguments is AddServicePageArguments
                ? (settings.arguments! as AddServicePageArguments).allowedScopes
                : const [ServiceScopeType.selectedProperties],
          ),
        ),
      ),
      AppRoutes.managerServiceScope => _gated<ServiceItem?>(
        settings,
        user!,
        ManagerPermission.services,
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
              allowedScopes: const [ServiceScopeType.selectedProperties],
            ),
          );
        },
      ),
      AppRoutes.managerServices => _gated(
        settings,
        user!,
        ManagerPermission.services,
        (context, access) => BlocProvider(
          create: (context) => _serviceCubit(context, access),
          child: const ServiceListPage(managerMode: true),
        ),
      ),
      AppRoutes.managerServiceDetail => _gated(
        settings,
        user!,
        ManagerPermission.services,
        (context, access) => BlocProvider(
          create: (context) => _serviceCubit(context, access),
          child: ServiceDetailPage(serviceId: id, managerMode: true),
        ),
      ),
      AppRoutes.managerServiceEdit => _gated(
        settings,
        user!,
        ManagerPermission.services,
        (context, access) => BlocProvider(
          create: (context) => _serviceCubit(context, access),
          child: EditServicePage(serviceId: id),
        ),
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
              rooms: _rooms(context, access),
            );
            return OwnerBillDetailCubit(
              getBill: GetOwnerBill(repository),
              recordPayment: RecordOwnerBillPayment(repository),
              deleteBill: DeleteOwnerBill(repository),
              invoiceId: id,
            )..load();
          },
          child: const OwnerBillDetailPage(
            canMarkPaid: false,
            canDelete: false,
          ),
        ),
      ),
      AppRoutes.managerMaintenance => _gated(
        settings,
        user!,
        ManagerPermission.maintenance,
        (context, access) => BlocProvider(
          create: (context) => OwnerMaintenanceListCubit(
            GetOwnerRepairs(_maintenanceRepository(context, access)),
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
            final repository = _maintenanceRepository(context, access);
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

  ManagerRoomRepository _rooms(BuildContext context, ManagerAccess access) =>
      FirebaseEnvironment.isInitialized
      ? FirestoreManagerRoomRepository(
          FirestoreRoomDataSource(
            FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
            FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
            operationContext: access.operationContext(access.assignment.id),
            contractRentApi: RoomContractRentApiDataSource(
              auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
              baseUrl: FirebaseEnvironment.apiBaseUrl,
            ),
          ),
          access,
          LifecycleApiDataSource(
            auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
            baseUrl: FirebaseEnvironment.apiBaseUrl,
          ),
        )
      : ManagerScopedRoomRepository(context.read<RoomRepository>(), access);

  ServiceRepository _services(BuildContext context, ManagerAccess access) =>
      FirebaseEnvironment.isInitialized
      ? FirestoreServiceRepository(
          FirestoreServiceDataSource(
            FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
            FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
            FirestoreRoomDataSource(
              FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
              FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
              operationContext: access.operationContext(access.assignment.id),
            ),
            operationContext: access.operationContext(access.assignment.id),
          ),
        )
      : ManagerScopedServiceRepository(
          context.read<ServiceRepository>(),
          access,
        );

  OwnerMaintenanceRepository _maintenanceRepository(
    BuildContext context,
    ManagerAccess access,
  ) => FirebaseEnvironment.isInitialized
      ? ManagerMaintenanceRepository(
          firestore: FirebaseFirestore.instanceFor(
            app: FirebaseEnvironment.app,
          ),
          auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
          access: access,
        )
      : ManagerScopedMaintenanceRepository(
          context.read<OwnerMaintenanceRepository>(),
          access,
        );

  ServiceCubit _serviceCubit(BuildContext context, ManagerAccess access) {
    final repository = _services(context, access);
    return ServiceCubit(
      getCatalog: GetServiceCatalog(repository),
      saveService: SaveService(repository),
      setStatus: SetServiceStatus(repository),
      removeService: RemoveOrArchiveService(repository),
    )..load();
  }

  ManagerRenterRepository _renters(
    BuildContext context,
    ManagerAccess access,
  ) => ManagerRenterRepository(
    FirebaseEnvironment.isInitialized
        ? context.read<FirestoreRenterRepository>()
        : context.read<RenterRepository>(),
    access,
    rooms: _rooms(context, access),
  );

  OwnerContractRepository _contracts(BuildContext context) =>
      FirebaseEnvironment.isInitialized
      ? context.read<OwnerContractRepository>()
      : context.read<MockOwnerContractRepository>();

  Widget _overview(ManagerAccess access, Widget child) => Builder(
    builder: (context) => BlocProvider(
      create: (context) => ManagerOverviewCubit(
        GetManagerOverview(
          access: access,
          rooms: _rooms(context, access),
          bills: ManagerBillRepository(
            context.read<OwnerBillRepository>(),
            access,
            rooms: _rooms(context, access),
          ),
          contracts: ManagerContractRepository(
            _contracts(context),
            access,
            rooms: _rooms(context, access),
          ),
          maintenance: _maintenanceRepository(context, access),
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
      // Manager assignments are keyed by Firebase Auth UID. `AuthUser.id` is
      // the business Users.user_id and is intentionally a different ID.
      managerId: user.authUid ?? user.id,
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
