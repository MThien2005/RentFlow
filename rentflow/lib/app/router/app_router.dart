import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/firebase_environment.dart';
import '../../features/auth/presentation/bloc/auth_cubit.dart';
import 'manager_router.dart';
import '../../features/auth/presentation/bloc/auth_state.dart';
import '../../features/auth/domain/entities/auth_user.dart';
import '../../features/auth/presentation/pages/account_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import '../../features/dashboard_owner/presentation/pages/owner_placeholder_page.dart';
import '../../features/property/presentation/pages/property_detail_page.dart';
import '../../features/property/presentation/pages/property_management_page.dart';
import '../../features/assignment/domain/repositories/manager_assignment_repository.dart';
import '../../features/assignment/domain/repositories/manager_activation_repository.dart';
import '../../features/assignment/domain/usecases/manager_usecases.dart';
import '../../features/assignment/domain/usecases/activate_manager_account.dart';
import '../../features/assignment/presentation/bloc/manager_activation_cubit.dart';
import '../../features/assignment/presentation/bloc/manager_detail_cubit.dart';
import '../../features/assignment/presentation/bloc/manager_form_cubit.dart';
import '../../features/assignment/presentation/bloc/manager_list_cubit.dart';
import '../../features/assignment/presentation/pages/manager_detail_page.dart';
import '../../features/assignment/presentation/pages/manager_form_page.dart';
import '../../features/assignment/presentation/pages/manager_form_route.dart';
import '../../features/assignment/presentation/pages/manager_list_page.dart';
import '../../features/assignment/presentation/pages/manager_activation_page.dart';
import '../../features/bill/domain/repositories/owner_bill_repository.dart';
import '../../features/bill/domain/repositories/invoice_creation_repository.dart';
import '../../features/bill/domain/entities/invoice_creation.dart';
import '../../features/bill/domain/usecases/invoice_creation_usecases.dart';
import '../../features/bill/domain/usecases/owner_bill_usecases.dart';
import '../../features/bill/presentation/bloc/invoice_creation_cubit.dart';
import '../../features/bill/presentation/bloc/owner_bill_detail_cubit.dart';
import '../../features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import '../../features/bill/presentation/pages/invoice_creation_page.dart';
import '../../features/bill/presentation/pages/owner_bill_detail_page.dart';
import '../../features/bill/presentation/pages/owner_bill_list_page.dart';
import '../../features/contract/domain/repositories/owner_contract_repository.dart';
import '../../features/contract/domain/repositories/contract_termination_api_repository.dart';
import '../../features/contract/domain/usecases/contract_termination_api_usecases.dart';
import '../../features/contract/domain/usecases/owner_contract_usecases.dart';
import '../../features/contract/presentation/bloc/owner_contract_detail_cubit.dart';
import '../../features/contract/presentation/bloc/owner_contract_list_cubit.dart';
import '../../features/contract/presentation/pages/owner_contract_detail_page.dart';
import '../../features/contract/presentation/pages/contract_termination_page.dart';
import '../../features/contract/presentation/bloc/contract_termination_cubit.dart';
import '../../features/contract/presentation/bloc/contract_deletion_cubit.dart';
import '../../features/contract/presentation/bloc/contract_edit_cubit.dart';
import '../../features/contract/presentation/pages/owner_contract_list_page.dart';
import '../../features/contract_document/domain/usecases/pick_local_contract_document.dart';
import '../../features/contract_document/domain/repositories/contract_document_picker_repository.dart';
import '../../features/contract_document/domain/repositories/contract_pdf_generation_repository.dart';
import '../../features/contract_document/domain/usecases/generate_contract_pdf.dart';
import '../../features/contract_document/presentation/bloc/contract_document_cubit.dart';
import '../../features/contract_document/presentation/pages/owner_contract_documents_page.dart';
import '../../features/payment/presentation/pages/owner_payment_setup_page.dart';
import '../../features/maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../../features/maintenance/domain/usecases/owner_maintenance_usecases.dart';
import '../../features/maintenance/presentation/bloc/owner_maintenance_detail_cubit.dart';
import '../../features/maintenance/presentation/bloc/owner_maintenance_list_cubit.dart';
import '../../features/maintenance/presentation/pages/owner_maintenance_detail_page.dart';
import '../../features/maintenance/presentation/pages/owner_maintenance_list_page.dart';
import '../../features/revenue/domain/usecases/get_revenue_report.dart';
import '../../features/revenue/presentation/bloc/revenue_cubit.dart';
import '../../features/revenue/presentation/pages/revenue_page.dart';
import '../../features/renter/domain/repositories/renter_repository.dart';
import '../../features/renter/data/repositories/firestore_renter_repository.dart';
import '../../features/renter/domain/usecases/get_renter_detail.dart';
import '../../features/renter/domain/usecases/remove_renter_profile.dart';
import '../../features/renter/domain/usecases/get_renter_directory.dart';
import '../../features/renter/domain/usecases/save_renter.dart';
import '../../features/renter/presentation/bloc/renter_detail_cubit.dart';
import '../../features/renter/presentation/bloc/renter_form_cubit.dart';
import '../../features/renter/presentation/bloc/renter_list_cubit.dart';
import '../../features/renter/presentation/pages/renter_detail_page.dart';
import '../../features/renter/presentation/pages/renter_form_page.dart';
import '../../features/renter/presentation/pages/renter_list_page.dart';
import '../../features/room/presentation/pages/room_detail_page.dart';
import '../../features/room/presentation/pages/room_list_page.dart';
import '../../features/room/presentation/pages/add_room_page.dart';
import '../../features/room/presentation/pages/edit_room_page.dart';
import '../../features/room/presentation/pages/update_room_status_page.dart';
import '../../features/service/domain/entities/service_records.dart';
import '../../features/service/presentation/pages/add_service_page.dart';
import '../../features/service/presentation/pages/edit_service_page.dart';
import '../../features/service/presentation/pages/service_complete_page.dart';
import '../../features/service/presentation/pages/service_detail_page.dart';
import '../../features/service/presentation/pages/service_list_page.dart';
import '../../features/service/presentation/pages/service_scope_page.dart';
import '../../features/tenant/account/domain/repositories/tenant_account_repository.dart';
import '../../features/tenant/account/domain/usecases/get_tenant_profile.dart';
import '../../features/tenant/account/domain/usecases/set_tenant_notifications.dart';
import '../../features/tenant/account/domain/usecases/update_tenant_profile.dart';
import '../../features/tenant/account/presentation/bloc/tenant_account_cubit.dart';
import '../../features/tenant/account/presentation/pages/tenant_account_page.dart';
import '../../features/tenant/account/presentation/pages/tenant_profile_edit_page.dart';
import '../../features/tenant/account/presentation/pages/tenant_settings_page.dart';
import '../../features/tenant/maintenance/domain/usecases/get_tenant_maintenance_requests.dart';
import '../../features/tenant/maintenance/domain/usecases/cancel_tenant_maintenance_request.dart';
import '../../features/tenant/maintenance/presentation/bloc/tenant_maintenance_list_cubit.dart';
import '../../features/tenant/maintenance/presentation/pages/tenant_maintenance_detail_page.dart';
import '../../features/tenant/maintenance/presentation/pages/tenant_maintenance_list_page.dart';
import '../../features/tenant/maintenance/domain/repositories/tenant_maintenance_repository.dart';
import '../../features/tenant/maintenance/domain/usecases/get_maintenance_rooms.dart';
import '../../features/tenant/maintenance/domain/usecases/submit_maintenance_request.dart';
import '../../features/tenant/maintenance/presentation/bloc/tenant_maintenance_cubit.dart';
import '../../features/tenant/maintenance/presentation/pages/tenant_maintenance_create_page.dart';
import '../../features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import '../../features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import '../../features/tenant/bill/domain/usecases/get_tenant_invoices.dart';
import '../../features/tenant/bill/presentation/bloc/tenant_bill_cubit.dart';
import '../../features/tenant/bill/presentation/pages/tenant_bill_detail_page.dart';
import '../../features/tenant/bill/presentation/pages/tenant_bill_list_page.dart';
import '../../features/tenant/contract/domain/entities/tenant_active_contract.dart';
import '../../features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import '../../features/tenant/contract/domain/usecases/get_tenant_contracts.dart';
import '../../features/tenant/contract/presentation/bloc/tenant_contract_cubit.dart';
import '../../features/tenant/contract/presentation/pages/tenant_contract_detail_page.dart';
import '../../features/tenant/contract/presentation/pages/tenant_contract_page.dart';
import '../../features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import '../../features/tenant/dashboard/presentation/bloc/tenant_dashboard_cubit.dart';
import '../../features/tenant/dashboard/presentation/pages/tenant_dashboard_page.dart';
import '../../features/tenant/link/presentation/tenant_link_page.dart';
import 'app_routes.dart';
import 'owner_route_arguments.dart';
import 'owner_sections.dart';

class AppRouter {
  const AppRouter({required this.authCubit});

  final AuthCubit authCubit;

  Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final routeName = settings.name ?? AppRoutes.login;
    if (ManagerRouter.handles(routeName)) {
      return ManagerRouter(authCubit).generate(settings);
    }
    if (routeName == AppRoutes.login) {
      return _page(settings, (_) => const LoginPage());
    }
    if (routeName == AppRoutes.managerActivation) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => ManagerActivationCubit(
            ActivateManagerAccount(context.read<ManagerActivationRepository>()),
          ),
          child: const ManagerActivationPage(),
        ),
      );
    }

    if (routeName == AppRoutes.tenantLink) {
      if (authCubit.currentUser?.role == UserRole.tenant ||
          authCubit.state is AuthTenantPending) {
        return _page(settings, (_) => const TenantLinkPage());
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantContract) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantContractCubit(
              GetTenantContracts(context.read<TenantContractRepository>()),
            )..load(user!.id),
            child: const TenantContractPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantAccount) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantAccountCubit(
              GetTenantProfile(context.read<TenantAccountRepository>()),
              UpdateTenantProfile(context.read<TenantAccountRepository>()),
              SetTenantNotifications(context.read<TenantAccountRepository>()),
            )..load(user!.id),
            child: const TenantAccountPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantProfileEdit) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantAccountCubit(
              GetTenantProfile(context.read<TenantAccountRepository>()),
              UpdateTenantProfile(context.read<TenantAccountRepository>()),
              SetTenantNotifications(context.read<TenantAccountRepository>()),
            )..load(user!.id),
            child: const TenantProfileEditPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantSettings) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantAccountCubit(
              GetTenantProfile(context.read<TenantAccountRepository>()),
              UpdateTenantProfile(context.read<TenantAccountRepository>()),
              SetTenantNotifications(context.read<TenantAccountRepository>()),
            )..load(user!.id),
            child: const TenantSettingsPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantMaintenance) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantMaintenanceListCubit(
              GetTenantMaintenanceRequests(
                context.read<TenantMaintenanceRepository>(),
              ),
            )..load(user!.id),
            child: const TenantMaintenanceListPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantMaintenanceDetail) {
      final user = authCubit.currentUser;
      final requestId = settings.arguments;
      if (user?.role == UserRole.tenant &&
          requestId is String &&
          requestId.isNotEmpty &&
          !requestId.contains('/')) {
        return _page(
          settings,
          (context) => TenantMaintenanceDetailPage(
            requestId: requestId,
            cancelRequest: CancelTenantMaintenanceRequest(
              context.read<TenantMaintenanceRepository>(),
            ),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantMaintenanceCreate) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantMaintenanceCubit(
              GetMaintenanceRooms(context.read<TenantMaintenanceRepository>()),
              SubmitMaintenanceRequest(
                context.read<TenantMaintenanceRepository>(),
              ),
            )..load(user!.id),
            child: const TenantMaintenanceCreatePage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantBills) {
      final user = authCubit.currentUser;
      if (user?.role == UserRole.tenant) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantBillCubit(
              GetTenantInvoices(context.read<TenantBillRepository>()),
            )..watch(user!.id),
            child: const TenantBillListPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantBillDetail) {
      final user = authCubit.currentUser;
      final invoice = settings.arguments;
      if (user?.role == UserRole.tenant &&
          invoice is TenantBillInvoice &&
          invoice.tenantId == user!.id) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantBillCubit(
              GetTenantInvoices(context.read<TenantBillRepository>()),
            )..watch(user.id),
            child: TenantBillDetailPage(invoice: invoice),
          ),
        );
      }
      if (user?.role == UserRole.tenant &&
          invoice is TenantBillNotificationTarget &&
          invoice.invoiceId.isNotEmpty &&
          !invoice.invoiceId.contains('/')) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantBillCubit(
              GetTenantInvoices(context.read<TenantBillRepository>()),
            )..watch(user!.id),
            child: TenantBillInvoiceTargetPage(
              invoiceId: invoice.invoiceId,
              expectedIssuedAt: invoice.issuedAt,
            ),
          ),
        );
      }
      if (user?.role == UserRole.tenant &&
          invoice is String &&
          invoice.isNotEmpty &&
          !invoice.contains('/')) {
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) => TenantBillCubit(
              GetTenantInvoices(context.read<TenantBillRepository>()),
            )..watch(user!.id),
            child: TenantBillInvoiceTargetPage(invoiceId: invoice),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantContractDetail) {
      final user = authCubit.currentUser;
      final contract = settings.arguments;
      if (user?.role == UserRole.tenant && contract is TenantActiveContract) {
        return _page(
          settings,
          (_) => TenantContractDetailPage(contract: contract),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.tenantHome) {
      if (authCubit.currentUser?.role == UserRole.tenant) {
        final user = authCubit.currentUser!;
        return _page(
          settings,
          (context) => BlocProvider(
            create: (context) =>
                TenantDashboardCubit(context.read<TenantDashboardRepository>())
                  ..load(user.id),
            child: const TenantDashboardPage(),
          ),
        );
      }
      return _page(
        const RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (authCubit.state is! AuthAuthenticated ||
        authCubit.currentUser?.role != UserRole.owner) {
      return _page(
        RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
      );
    }

    if (routeName == AppRoutes.profile) {
      final user = authCubit.currentUser!;
      return _page(
        settings,
        (context) => AccountPage(
          user: user,
          onSignOut: () async {
            await authCubit.signOut();
            if (!context.mounted) return;
            Navigator.of(
              context,
            ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
          },
        ),
      );
    }

    if (routeName == AppRoutes.paymentSetup) {
      return _page(settings, (_) => const OwnerPaymentSetupPage());
    }
    if (routeName == AppRoutes.contractDocuments) {
      final ownerUid = authCubit.currentUser?.authUid ?? '';
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => ContractDocumentCubit(
            GetOwnerContracts(context.read<OwnerContractRepository>()),
            PickLocalContractDocument(
              context.read<ContractDocumentPickerRepository>(),
            ),
            GenerateContractPdf(
              context.read<ContractPdfGenerationRepository>(),
            ),
            ownerUid: ownerUid,
          )..load(),
          child: const OwnerContractDocumentsPage(),
        ),
      );
    }

    if (routeName == AppRoutes.ownerDashboard) {
      return _page(settings, (_) => const OwnerDashboardPage());
    }
    if (routeName == AppRoutes.houses) {
      return _page(settings, (_) => const PropertyManagementPage());
    }
    if (routeName == AppRoutes.houseDetails) {
      final propertyId = settings.arguments;
      return _page(
        settings,
        (_) => PropertyDetailPage(
          propertyId: propertyId is String ? propertyId : '',
        ),
      );
    }
    if (routeName == AppRoutes.rooms) {
      final args = settings.arguments;
      final request = args is RoomListRouteArguments ? args : null;
      return _page(
        settings,
        (_) => RoomListPage(
          propertyId: request?.propertyId,
          vacantOnly: request?.vacantOnly ?? false,
        ),
      );
    }
    if (routeName == AppRoutes.roomDetails) {
      final roomId = settings.arguments;
      return _page(
        settings,
        (_) => switch (roomId) {
          String id => RoomDetailPage(roomId: id),
          RoomDetailRouteArguments args => RoomDetailPage(
            roomId: args.roomId,
            openCreateTenancy: args.openCreateTenancy,
            initialTab: args.initialTab,
          ),
          _ => const RoomDetailPage(roomId: ''),
        },
      );
    }
    if (routeName == AppRoutes.roomAdd) {
      return _page(settings, (_) => const AddRoomPage());
    }
    if (routeName == AppRoutes.roomEdit) {
      final args = settings.arguments;
      final roomId = args is RoomFormRouteArguments ? args.roomId : '';
      return _page(settings, (_) => EditRoomPage(roomId: roomId));
    }
    if (routeName == AppRoutes.roomStatus) {
      final args = settings.arguments;
      final roomId = args is RoomFormRouteArguments ? args.roomId : '';
      return _page(settings, (_) => UpdateRoomStatusPage(roomId: roomId));
    }
    if (routeName == AppRoutes.managers) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => ManagerListCubit(
            GetManagers(context.read<ManagerAssignmentRepository>()),
            authCubit.currentUser!,
          )..load(),
          child: const ManagerListPage(),
        ),
      );
    }
    if (routeName == AppRoutes.managerDetails) {
      final id = settings.arguments is String
          ? settings.arguments! as String
          : '';
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) {
            final repository = context.read<ManagerAssignmentRepository>();
            return ManagerDetailCubit(
              getManager: GetManager(repository),
              getManagers: GetManagers(repository),
              setStatus: SetManagerStatus(repository),
              changeProperty: ChangeManagerProperty(repository),
              changeProperties: ChangeManagerProperties(repository),
              actor: authCubit.currentUser!,
              managerId: id,
            )..load();
          },
          child: const ManagerDetailPage(),
        ),
      );
    }
    if (routeName == AppRoutes.managerForm) {
      final args = settings.arguments is ManagerFormRouteArguments
          ? settings.arguments! as ManagerFormRouteArguments
          : const ManagerFormRouteArguments();
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) {
            final repository = context.read<ManagerAssignmentRepository>();
            return ManagerFormCubit(
              mode: args.mode,
              getManager: GetManager(repository),
              getManagers: GetManagers(repository),
              createManager: CreateManager(repository),
              updateInfo: UpdateManagerInfo(repository),
              updatePermissions: UpdateManagerPermissions(repository),
              actor: authCubit.currentUser!,
              managerId: args.managerId,
            )..load();
          },
          child: const ManagerFormPage(),
        ),
      );
    }
    if (routeName == AppRoutes.contracts) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => OwnerContractListCubit(
            GetOwnerContracts(context.read<OwnerContractRepository>()),
          )..load(),
          child: const OwnerContractListPage(),
        ),
      );
    }
    if (routeName == AppRoutes.contractDetails) {
      final id = settings.arguments is String
          ? settings.arguments! as String
          : '';
      return _page(
        settings,
        (context) => MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (context) => OwnerContractDetailCubit(
                GetOwnerContract(context.read<OwnerContractRepository>()),
                id,
              )..load(),
            ),
            BlocProvider(
              create: (context) => ContractDeletionCubit(
                GetContractDeletionPreview(
                  context.read<ContractTerminationApiRepository>(),
                ),
                DeleteOrArchiveContract(
                  context.read<ContractTerminationApiRepository>(),
                ),
              ),
            ),
            BlocProvider(
              create: (context) => ContractEditCubit(
                UpdateOwnerContractTerms(
                  context.read<ContractTerminationApiRepository>(),
                ),
              ),
            ),
          ],
          child: const OwnerContractDetailPage(),
        ),
      );
    }
    if (routeName == AppRoutes.contractTermination) {
      final id = settings.arguments is String
          ? settings.arguments! as String
          : '';
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => ContractTerminationCubit(
            contractId: id,
            getContract: GetOwnerContract(
              context.read<OwnerContractRepository>(),
            ),
            getBills: GetOwnerBills(context.read<OwnerBillRepository>()),
            getPreview: GetContractTerminationPreview(
              context.read<ContractTerminationApiRepository>(),
            ),
            terminate: SubmitContractTermination(
              context.read<ContractTerminationApiRepository>(),
            ),
          )..load(),
          child: ContractTerminationPage(contractId: id),
        ),
      );
    }
    if (routeName == AppRoutes.bills) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => OwnerBillListCubit(
            GetOwnerBills(context.read<OwnerBillRepository>()),
          )..load(),
          child: const OwnerBillListPage(createRoute: AppRoutes.billCreate),
        ),
      );
    }
    if (routeName == AppRoutes.billCreate) {
      final arguments = settings.arguments;
      if (arguments is! InvoiceCreationRouteArguments) {
        return _page<String>(
          settings,
          (_) => const _InvalidInvoiceCreationRoutePage(),
        );
      }
      return _page<String>(settings, (context) {
        final repository = context.read<InvoiceCreationRepository>();
        return BlocProvider(
          create: (_) =>
              InvoiceCreationCubit(
                getCatalog: GetInvoiceCreationCatalog(repository),
                createInvoice: CreateInvoice(repository),
                recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
              )..load(
                arguments.propertyId,
                periodStart: arguments.finalSettlementMoveOutDate == null
                    ? null
                    : DateTime(
                        arguments.finalSettlementMoveOutDate!.year,
                        arguments.finalSettlementMoveOutDate!.month,
                      ),
              ),
          child: InvoiceCreationPage(
            propertyId: arguments.propertyId,
            initialRoomId: arguments.roomId,
            finalSettlementContractId: arguments.contractId,
            finalSettlementTenantId: arguments.tenantId,
            finalSettlementMoveOutDate: arguments.finalSettlementMoveOutDate,
            finalSettlementSourceInvoiceId:
                arguments.finalSettlementSourceInvoiceId,
            finalSettlementSourceInvoiceTotal:
                arguments.finalSettlementSourceInvoiceTotal,
            finalSettlementSourceInvoicePaid:
                arguments.finalSettlementSourceInvoicePaid,
            finalSettlementSourceInvoiceRemaining:
                arguments.finalSettlementSourceInvoiceRemaining,
          ),
        );
      });
    }
    if (routeName == AppRoutes.billDetails) {
      final id = settings.arguments is String
          ? settings.arguments! as String
          : '';
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) {
            final repository = context.read<OwnerBillRepository>();
            return OwnerBillDetailCubit(
              getBill: GetOwnerBill(repository),
              recordPayment: RecordOwnerBillPayment(repository),
              deleteBill: DeleteOwnerBill(repository),
              invoiceId: id,
            )..watch();
          },
          child: const OwnerBillDetailPage(),
        ),
      );
    }
    if (routeName == AppRoutes.maintenance) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => OwnerMaintenanceListCubit(
            GetOwnerRepairs(context.read<OwnerMaintenanceRepository>()),
          )..load(),
          child: const OwnerMaintenanceListPage(),
        ),
      );
    }
    if (routeName == AppRoutes.maintenanceDetails) {
      final id = settings.arguments is String
          ? settings.arguments! as String
          : '';
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) {
            final repository = context.read<OwnerMaintenanceRepository>();
            return OwnerMaintenanceDetailCubit(
              getRepair: GetOwnerRepair(repository),
              updateStatus: UpdateOwnerRepairStatus(repository),
              requestId: id,
            )..load();
          },
          child: const OwnerMaintenanceDetailPage(),
        ),
      );
    }
    if (routeName == AppRoutes.revenue) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) => RevenueCubit(
            GetRevenueReport(context.read<OwnerBillRepository>()),
          )..load(),
          child: const RevenuePage(),
        ),
      );
    }
    if (routeName == AppRoutes.tenants) {
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) =>
              RenterListCubit(GetRenterDirectory(_renterRepository(context)))
                ..load(),
          child: const RenterListPage(),
        ),
      );
    }
    if (routeName == AppRoutes.renterDetails) {
      final renterId = settings.arguments is String
          ? settings.arguments as String
          : '';
      return _page(settings, (context) {
        final repository = _renterRepository(context);
        return BlocProvider(
          create: (_) => RenterDetailCubit(
            GetRenterDetail(repository),
            removeProfile: RemoveRenterProfile(repository),
          )..load(renterId),
          child: RenterDetailPage(
            renterId: renterId,
            canRemoveProfile: FirebaseEnvironment.isInitialized,
          ),
        );
      });
    }
    if (routeName == AppRoutes.renterForm) {
      final args = settings.arguments;
      final renterId = args is RenterFormRouteArguments ? args.renterId : null;
      return _page(
        settings,
        (context) => BlocProvider(
          create: (context) {
            final repository = _renterRepository(context);
            return RenterFormCubit(
              getDirectory: GetRenterDirectory(repository),
              getDetail: GetRenterDetail(repository),
              saveRenter: SaveRenter(repository),
              renterId: renterId,
            )..load();
          },
          child: const RenterFormPage(),
        ),
      );
    }
    if (routeName == AppRoutes.services) {
      return _page<void>(settings, (_) => const ServiceListPage());
    }
    if (routeName == AppRoutes.serviceAdd) {
      final arguments = settings.arguments;
      final serviceArguments = arguments is AddServicePageArguments
          ? arguments
          : null;
      return _page<ServiceItem?>(
        settings,
        (_) => AddServicePage(
          returnServiceToCaller:
              serviceArguments?.returnServiceToCaller ?? false,
          initialRoomId: serviceArguments?.initialRoomId,
          allowedScopes:
              serviceArguments?.allowedScopes ?? ServiceScopeType.values,
        ),
      );
    }
    if (routeName == AppRoutes.serviceScope) {
      final draft = settings.arguments;
      if (draft is ServiceDraft) {
        return _page<ServiceItem?>(
          settings,
          (_) => ServiceScopePage(draft: draft),
        );
      }
      if (draft is ServiceScopePageArguments) {
        return _page<ServiceItem?>(
          settings,
          (_) => ServiceScopePage(
            draft: draft.draft,
            initialRoomId: draft.initialRoomId,
            returnToCaller: draft.returnToCaller,
            allowedScopes: draft.allowedScopes,
          ),
        );
      }
    }
    if (routeName == AppRoutes.serviceComplete) {
      final serviceId = settings.arguments;
      return _page<void>(
        settings,
        (_) => ServiceCompletePage(
          serviceId: serviceId is String ? serviceId : '',
        ),
      );
    }
    if (routeName == AppRoutes.serviceDetails) {
      final serviceId = settings.arguments;
      return _page<void>(
        settings,
        (_) =>
            ServiceDetailPage(serviceId: serviceId is String ? serviceId : ''),
      );
    }
    if (routeName == AppRoutes.serviceEdit) {
      final serviceId = settings.arguments;
      return _page<void>(
        settings,
        (_) => EditServicePage(serviceId: serviceId is String ? serviceId : ''),
      );
    }

    final section =
        OwnerSections.byRoute[routeName] ??
        const OwnerSection(
          route: '/owner/not-found',
          title: 'Không tìm thấy trang',
          description: 'Đường dẫn này chưa được khai báo trong RentFlow.',
          icon: Icons.error_outline_rounded,
        );
    return _page(settings, (context) => OwnerPlaceholderPage(section: section));
  }

  RenterRepository _renterRepository(BuildContext context) =>
      FirebaseEnvironment.isInitialized
      ? context.read<FirestoreRenterRepository>()
      : context.read<RenterRepository>();

  Route<T> _page<T>(RouteSettings settings, WidgetBuilder builder) {
    if (_isOwnerTabRoute(settings.name)) {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        return _OwnerTabCupertinoRoute<T>(settings: settings, builder: builder);
      }
      return _OwnerTabMaterialRoute<T>(settings: settings, builder: builder);
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoPageRoute<T>(settings: settings, builder: builder);
    }
    return MaterialPageRoute<T>(settings: settings, builder: builder);
  }

  bool _isOwnerTabRoute(String? routeName) => const {
    AppRoutes.ownerDashboard,
    AppRoutes.houses,
    AppRoutes.rooms,
    AppRoutes.services,
    AppRoutes.more,
  }.contains(routeName);
}

class _OwnerTabCupertinoRoute<T> extends CupertinoPageRoute<T> {
  _OwnerTabCupertinoRoute({required super.settings, required super.builder});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

class _InvalidInvoiceCreationRoutePage extends StatelessWidget {
  const _InvalidInvoiceCreationRoutePage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tạo hóa đơn')),
    body: const Center(
      child: Text('Không thể mở hóa đơn phòng. Hãy quay lại và thử lại.'),
    ),
  );
}

class _OwnerTabMaterialRoute<T> extends MaterialPageRoute<T> {
  _OwnerTabMaterialRoute({required super.settings, required super.builder});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
