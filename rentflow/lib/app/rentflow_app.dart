import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/pages/login_page.dart';
import '../core/network/firebase_environment.dart';
import '../features/auth/data/datasources/firestore_auth_data_source.dart';
import '../features/auth/data/datasources/firebase_auth_data_source.dart';
import '../features/auth/data/repositories/firebase_auth_repository.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/domain/usecases/sign_in_with_credentials.dart';
import '../features/auth/domain/usecases/sign_out.dart';
import '../features/auth/domain/usecases/manage_auth_session.dart';
import '../features/auth/presentation/bloc/auth_cubit.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/auth/domain/entities/auth_user.dart';
import '../features/dashboard_owner/data/repositories/firestore_owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/entities/owner_dashboard_snapshot.dart';
import '../features/dashboard_owner/domain/repositories/owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/usecases/get_owner_dashboard.dart';
import '../features/dashboard_owner/presentation/bloc/owner_dashboard_cubit.dart';
import '../features/property/data/repositories/firestore_property_repository.dart';
import '../features/lifecycle/data/lifecycle_api_data_source.dart';
import '../features/property/domain/repositories/property_repository.dart';
import '../features/property/presentation/bloc/property_cubit.dart';
import '../features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import '../features/assignment/data/repositories/firestore_manager_assignment_repository.dart';
import '../features/assignment/data/repositories/firestore_manager_activation_repository.dart';
import '../features/assignment/domain/repositories/manager_assignment_repository.dart';
import '../features/assignment/domain/repositories/manager_activation_repository.dart';
import '../features/bill/domain/repositories/owner_bill_repository.dart';
import '../features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import '../features/bill/data/datasources/billing_api_data_source.dart';
import '../features/bill/domain/repositories/invoice_creation_repository.dart';
import '../features/bill/domain/entities/invoice_creation.dart';
import '../features/bill/domain/entities/owner_invoice.dart';
import '../features/room/domain/entities/room_records.dart';
import '../features/contract/data/repositories/mock_owner_contract_repository.dart';
import '../features/contract/data/repositories/firestore_owner_contract_repository.dart';
import '../features/contract/data/datasources/contract_termination_api_data_source.dart';
import '../features/contract/data/repositories/hybrid_contract_termination_repository.dart';
import '../features/contract/domain/repositories/owner_contract_repository.dart';
import '../features/contract/domain/repositories/contract_termination_api_repository.dart';
import '../features/contract_document/data/datasources/contract_document_api_data_source.dart';
import '../features/contract_document/data/repositories/file_picker_contract_document_repository.dart';
import '../features/contract_document/data/repositories/hybrid_contract_pdf_generation_repository.dart';
import '../features/contract_document/domain/entities/generated_contract_pdf.dart';
import '../features/contract_document/domain/repositories/contract_document_picker_repository.dart';
import '../features/contract_document/domain/repositories/contract_pdf_generation_repository.dart';
import '../features/maintenance/data/datasources/firestore_owner_maintenance_data_source.dart';
import '../features/maintenance/data/repositories/firestore_owner_maintenance_repository.dart';
import '../features/maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../features/renter/data/repositories/mock_renter_repository.dart';
import '../features/renter/data/repositories/firestore_renter_repository.dart';
import '../features/renter/domain/repositories/renter_repository.dart';
import '../features/room/data/datasources/mock_room_data_source.dart';
import '../features/room/data/datasources/firestore_room_data_source.dart';
import '../features/room/data/datasources/room_contract_rent_api_data_source.dart';
import '../features/room/data/repositories/mock_room_repository.dart';
import '../features/room/data/repositories/firestore_room_repository.dart';
import '../features/room/domain/repositories/room_repository.dart';
import '../features/room/presentation/bloc/room_cubit.dart';
import '../features/service/data/datasources/firestore_service_data_source.dart';
import '../features/service/data/repositories/firestore_service_repository.dart';
import '../features/service/domain/entities/service_records.dart';
import '../features/service/domain/repositories/service_repository.dart';
import '../features/service/domain/usecases/get_service_catalog.dart';
import '../features/service/domain/usecases/save_service.dart';
import '../features/service/domain/usecases/set_service_status.dart';
import '../features/service/domain/usecases/remove_or_archive_service.dart';
import '../features/service/presentation/bloc/service_cubit.dart';
import '../features/utility/data/datasources/firestore_utility_rate_data_source.dart';
import '../features/utility/data/repositories/firestore_utility_rate_repository.dart';
import '../features/utility/domain/entities/utility_rate.dart';
import '../features/utility/domain/repositories/utility_rate_repository.dart';
import '../features/utility/domain/usecases/get_utility_rates.dart';
import '../features/utility/domain/usecases/set_utility_rate.dart';
import '../features/utility/domain/usecases/remove_utility_rate.dart';
import '../features/utility/presentation/bloc/utility_rate_cubit.dart';
import '../features/tenant/maintenance/data/repositories/mock_tenant_maintenance_repository.dart';
import '../features/tenant/maintenance/data/repositories/firestore_tenant_maintenance_repository.dart';
import '../features/tenant/maintenance/domain/repositories/tenant_maintenance_repository.dart';
import '../features/tenant/maintenance/domain/entities/tenant_maintenance.dart';
import '../features/tenant/account/data/repositories/mock_tenant_account_repository.dart';
import '../features/tenant/account/data/repositories/firestore_tenant_account_repository.dart';
import '../features/tenant/account/domain/entities/tenant_profile.dart';
import '../features/tenant/account/domain/repositories/tenant_account_repository.dart';
import '../features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import '../features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import '../features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import '../features/tenant/contract/data/repositories/firestore_tenant_contract_repository.dart';
import '../features/tenant/contract/domain/entities/tenant_active_contract.dart';
import '../features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import '../features/tenant/dashboard/data/repositories/firestore_tenant_dashboard_repository.dart';
import '../features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import '../features/tenant/link/domain/tenant_link_repository.dart';
import '../features/tenant/link/data/firestore_tenant_link_repository.dart';
import '../features/tenant/dashboard/domain/entities/tenant_dashboard.dart';
import '../features/notifications/data/repositories/firestore_notification_repository.dart';
import '../features/notifications/domain/repositories/notification_repository.dart';
import '../features/notifications/domain/entities/in_app_notification.dart';
import '../features/payment/data/datasources/payos_api_data_source.dart';
import '../features/payment/data/repositories/hybrid_payos_payment_repository.dart';
import '../features/payment/domain/repositories/payos_payment_repository.dart';
import '../features/payment/presentation/bloc/payos_payment_cubit.dart';
import '../features/payment/domain/entities/payos_payment.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';
import 'theme/app_theme.dart';
import 'theme/app_theme_cubit.dart';

class RentFlowApp extends StatelessWidget {
  const RentFlowApp({
    this.authRepository,
    this.propertyRepositoryBuilder,
    this.roomRepositoryBuilder,
    this.contractRepositoryBuilder,
    this.ownerMaintenanceRepositoryBuilder,
    this.tenantContractRepository,
    this.tenantDashboardRepository,
    this.tenantBillRepository,
    this.tenantMaintenanceRepository,
    this.tenantAccountRepository,
    this.serviceRepositoryBuilder,
    this.utilityRateRepositoryBuilder,
    this.ownerBillRepositoryBuilder,
    this.invoiceCreationRepositoryBuilder,
    this.ownerDashboardRepository,
    this.payosPaymentRepository,
    this.restoreSession = true,
    super.key,
  });

  final AuthRepository? authRepository;
  final PropertyRepository Function(BuildContext)? propertyRepositoryBuilder;
  final RoomRepository Function(BuildContext)? roomRepositoryBuilder;
  final OwnerContractRepository Function(BuildContext)?
  contractRepositoryBuilder;
  final OwnerMaintenanceRepository Function(BuildContext)?
  ownerMaintenanceRepositoryBuilder;
  final TenantContractRepository? tenantContractRepository;
  final TenantDashboardRepository? tenantDashboardRepository;
  final TenantBillRepository? tenantBillRepository;
  final TenantMaintenanceRepository? tenantMaintenanceRepository;
  final TenantAccountRepository? tenantAccountRepository;
  final ServiceRepository Function(BuildContext)? serviceRepositoryBuilder;
  final UtilityRateRepository Function(BuildContext)?
  utilityRateRepositoryBuilder;
  final OwnerBillRepository Function(BuildContext)? ownerBillRepositoryBuilder;
  final InvoiceCreationRepository Function(BuildContext)?
  invoiceCreationRepositoryBuilder;
  final OwnerDashboardRepository? ownerDashboardRepository;
  final PayosPaymentRepository? payosPaymentRepository;
  final bool restoreSession;

  @override
  Widget build(BuildContext context) {
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    ServiceRepository createServiceRepository(BuildContext context) {
      final injected = serviceRepositoryBuilder?.call(context);
      if (injected != null) return injected;
      if (!FirebaseEnvironment.isInitialized) {
        return const _UnavailableServiceRepository();
      }
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      return FirestoreServiceRepository(
        FirestoreServiceDataSource(
          firestore,
          auth,
          FirestoreRoomDataSource(firestore, auth),
        ),
        LifecycleApiDataSource(
          auth: auth,
          baseUrl: FirebaseEnvironment.apiBaseUrl,
        ),
      );
    }

    UtilityRateRepository createUtilityRateRepository(BuildContext context) {
      final injected = utilityRateRepositoryBuilder?.call(context);
      if (injected != null) return injected;
      if (!FirebaseEnvironment.isInitialized) {
        return const _UnavailableUtilityRateRepository();
      }
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      return FirestoreUtilityRateRepository(
        FirestoreUtilityRateDataSource(
          firestore,
          auth,
          FirestoreRoomDataSource(firestore, auth),
        ),
        LifecycleApiDataSource(
          auth: auth,
          baseUrl: FirebaseEnvironment.apiBaseUrl,
        ),
      );
    }

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>(
          create: (_) =>
              authRepository ??
              FirebaseAuthRepository(
                FirebaseAuthDataSource(
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                ),
                FirestoreAuthDataSource(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                ),
              ),
        ),
        RepositoryProvider<TenantAccountRepository>(
          create: (_) =>
              tenantAccountRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreTenantAccountRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                    )
                  : const _UnavailableTenantAccountRepository()),
        ),
        RepositoryProvider<TenantBillRepository>(
          create: (_) =>
              tenantBillRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreTenantBillRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                    )
                  : const _UnavailableTenantBillRepository()),
        ),
        RepositoryProvider<NotificationRepository>(
          create: (_) => FirebaseEnvironment.isInitialized
              ? FirestoreNotificationRepository(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                  LifecycleApiDataSource(
                    auth: FirebaseAuth.instanceFor(
                      app: FirebaseEnvironment.app,
                    ),
                    baseUrl: FirebaseEnvironment.apiBaseUrl,
                  ),
                )
              : const _UnavailableNotificationRepository(),
        ),
        RepositoryProvider<TenantContractRepository>(
          create: (_) =>
              tenantContractRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreTenantContractRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                    )
                  : const _UnavailableTenantContractRepository()),
        ),
        RepositoryProvider<TenantLinkRepository>(
          create: (_) => FirebaseEnvironment.isInitialized
              ? FirestoreTenantLinkRepository(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                )
              : const _UnavailableTenantLinkRepository(),
        ),
        RepositoryProvider<TenantMaintenanceRepository>(
          create: (_) =>
              tenantMaintenanceRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreTenantMaintenanceRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                      lifecycleApi: LifecycleApiDataSource(
                        auth: FirebaseAuth.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        baseUrl: FirebaseEnvironment.apiBaseUrl,
                      ),
                    )
                  : const _UnavailableTenantMaintenanceRepository()),
        ),
        RepositoryProvider<TenantDashboardRepository>(
          create: (_) =>
              tenantDashboardRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreTenantDashboardRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                    )
                  : const _UnavailableTenantDashboardRepository()),
        ),
        RepositoryProvider<OwnerDashboardRepository>(
          create: (_) =>
              ownerDashboardRepository ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreOwnerDashboardRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                    )
                  : const _UnavailableOwnerDashboardRepository()),
        ),
        RepositoryProvider<MockRoomDataSource>(
          create: (_) => MockRoomDataSource(),
        ),
        RepositoryProvider<RoomRepository>(
          create: (context) {
            if (FirebaseEnvironment.isInitialized) {
              final firestore = FirebaseFirestore.instanceFor(
                app: FirebaseEnvironment.app,
              );
              final auth = FirebaseAuth.instanceFor(
                app: FirebaseEnvironment.app,
              );
              return FirestoreRoomRepository(
                FirestoreRoomDataSource(
                  firestore,
                  auth,
                  contractRentApi: RoomContractRentApiDataSource(
                    auth: auth,
                    baseUrl: FirebaseEnvironment.apiBaseUrl,
                  ),
                ),
                LifecycleApiDataSource(
                  auth: auth,
                  baseUrl: FirebaseEnvironment.apiBaseUrl,
                ),
              );
            }
            return MockRoomRepository(
              dataSource: context.read<MockRoomDataSource>(),
            );
          },
        ),
        RepositoryProvider<RenterRepository>(
          create: (context) {
            if (FirebaseEnvironment.isInitialized) {
              final firestore = FirebaseFirestore.instanceFor(
                app: FirebaseEnvironment.app,
              );
              final auth = FirebaseAuth.instanceFor(
                app: FirebaseEnvironment.app,
              );
              return FirestoreRenterRepository(
                firestore,
                auth,
                FirestoreRoomDataSource(firestore, auth),
                lifecycleApi: LifecycleApiDataSource(
                  auth: auth,
                  baseUrl: FirebaseEnvironment.apiBaseUrl,
                ),
              );
            }
            return MockRenterRepository(
              roomRepository: context.read<RoomRepository>(),
            );
          },
        ),
        RepositoryProvider<FirestoreRenterRepository>(
          create: (_) {
            final firestore = FirebaseFirestore.instanceFor(
              app: FirebaseEnvironment.app,
            );
            final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
            return FirestoreRenterRepository(
              firestore,
              auth,
              FirestoreRoomDataSource(firestore, auth),
              lifecycleApi: LifecycleApiDataSource(
                auth: auth,
                baseUrl: FirebaseEnvironment.apiBaseUrl,
              ),
            );
          },
        ),
        RepositoryProvider<ManagerAssignmentRepository>(
          create: (context) => FirebaseEnvironment.isInitialized
              ? FirestoreManagerAssignmentRepository(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                )
              : MockManagerAssignmentRepository(
                  roomRepository: context.read<RoomRepository>(),
                ),
        ),
        RepositoryProvider<ManagerActivationRepository>(
          create: (_) => FirestoreManagerActivationRepository(
            FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
            FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
          ),
        ),
        RepositoryProvider<OwnerBillRepository>(
          create: (context) =>
              ownerBillRepositoryBuilder?.call(context) ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreOwnerInvoiceRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                      FirestoreRoomDataSource(
                        FirebaseFirestore.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                      ),
                      billingApi: BillingApiDataSource(
                        auth: FirebaseAuth.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        baseUrl: FirebaseEnvironment.apiBaseUrl,
                      ),
                    )
                  : const _UnavailableOwnerInvoiceRepository()),
        ),
        RepositoryProvider<InvoiceCreationRepository>(
          create: (context) =>
              invoiceCreationRepositoryBuilder?.call(context) ??
              (FirebaseEnvironment.isInitialized
                  ? FirestoreOwnerInvoiceRepository(
                      FirebaseFirestore.instanceFor(
                        app: FirebaseEnvironment.app,
                      ),
                      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                      FirestoreRoomDataSource(
                        FirebaseFirestore.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                      ),
                      billingApi: BillingApiDataSource(
                        auth: FirebaseAuth.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        baseUrl: FirebaseEnvironment.apiBaseUrl,
                      ),
                    )
                  : const _UnavailableOwnerInvoiceRepository()),
        ),
        RepositoryProvider<MockOwnerContractRepository>(
          create: (context) => MockOwnerContractRepository(
            roomRepository: context.read<RoomRepository>(),
            renterRepository: context.read<RenterRepository>(),
          ),
        ),
        RepositoryProvider<OwnerContractRepository>(
          create: (context) =>
              contractRepositoryBuilder?.call(context) ??
              FirestoreOwnerContractRepository(
                FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                FirestoreRoomDataSource(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                ),
              ),
        ),
        RepositoryProvider<ContractTerminationApiRepository>(
          create: (_) => HybridContractTerminationRepository(
            ContractTerminationApiDataSource(
              auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
              baseUrl: FirebaseEnvironment.apiBaseUrl,
            ),
          ),
        ),
        RepositoryProvider<OwnerMaintenanceRepository>(
          create: (context) =>
              ownerMaintenanceRepositoryBuilder?.call(context) ??
              FirestoreOwnerMaintenanceRepository(
                FirestoreOwnerMaintenanceDataSource(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                ),
              ),
        ),
        RepositoryProvider<PropertyRepository>(
          create: (context) =>
              propertyRepositoryBuilder?.call(context) ??
              FirestorePropertyRepository(
                FirestoreRoomDataSource(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                  contractRentApi: RoomContractRentApiDataSource(
                    auth: FirebaseAuth.instanceFor(
                      app: FirebaseEnvironment.app,
                    ),
                    baseUrl: FirebaseEnvironment.apiBaseUrl,
                  ),
                ),
                LifecycleApiDataSource(
                  auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                  baseUrl: FirebaseEnvironment.apiBaseUrl,
                ),
              ),
        ),
        RepositoryProvider<ServiceRepository>(create: createServiceRepository),
        RepositoryProvider<UtilityRateRepository>(
          create: createUtilityRateRepository,
        ),
        RepositoryProvider<PayosPaymentRepository>(
          create: (_) =>
              payosPaymentRepository ??
              (FirebaseEnvironment.isInitialized
                  ? HybridPayosPaymentRepository(
                      PayosApiDataSource(
                        auth: FirebaseAuth.instanceFor(
                          app: FirebaseEnvironment.app,
                        ),
                        baseUrl: FirebaseEnvironment.apiBaseUrl,
                      ),
                    )
                  : const _UnavailablePayosPaymentRepository()),
        ),
        RepositoryProvider<ContractDocumentPickerRepository>(
          create: (_) => const FilePickerContractDocumentRepository(),
        ),
        RepositoryProvider<ContractPdfGenerationRepository>(
          create: (_) => FirebaseEnvironment.isInitialized
              ? HybridContractPdfGenerationRepository(
                  ContractDocumentApiDataSource(
                    auth: FirebaseAuth.instanceFor(
                      app: FirebaseEnvironment.app,
                    ),
                    baseUrl: FirebaseEnvironment.apiBaseUrl,
                  ),
                )
              : const _UnavailableContractPdfGenerationRepository(),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => AppThemeCubit()),
          BlocProvider(
            create: (context) => AuthCubit(
              signIn: SignInWithCredentials(context.read<AuthRepository>()),
              signOut: SignOut(context.read<AuthRepository>()),
              session: restoreSession
                  ? ManageAuthSession(context.read<AuthRepository>())
                  : null,
            )..start(),
          ),
          BlocProvider(
            create: (context) => OwnerDashboardCubit(
              GetOwnerDashboard(context.read<OwnerDashboardRepository>()),
            ),
          ),
          BlocProvider(
            create: (context) => RoomCubit(
              roomRepositoryBuilder?.call(context) ??
                  context.read<RoomRepository>(),
            ),
          ),
          BlocProvider(
            create: (context) =>
                PropertyCubit(context.read<PropertyRepository>()),
          ),
          BlocProvider(
            create: (context) => ServiceCubit(
              getCatalog: GetServiceCatalog(context.read<ServiceRepository>()),
              saveService: SaveService(context.read<ServiceRepository>()),
              setStatus: SetServiceStatus(context.read<ServiceRepository>()),
              removeService: RemoveOrArchiveService(
                context.read<ServiceRepository>(),
              ),
            ),
          ),
          BlocProvider(
            create: (context) => UtilityRateCubit(
              getRates: GetUtilityRates(context.read<UtilityRateRepository>()),
              setRate: SetUtilityRate(context.read<UtilityRateRepository>()),
              removeRate: RemoveUtilityRate(
                context.read<UtilityRateRepository>(),
              ),
            ),
          ),
          BlocProvider(
            create: (context) =>
                PayosPaymentCubit(context.read<PayosPaymentRepository>()),
          ),
        ],
        child: Builder(
          builder: (context) {
            final router = AppRouter(authCubit: context.read<AuthCubit>());
            return BlocBuilder<AppThemeCubit, ThemeMode>(
              builder: (context, themeMode) {
                return MaterialApp(
                  debugShowCheckedModeBanner: false,
                  title: 'RentFlow',
                  theme: AppTheme.light,
                  darkTheme: AppTheme.dark,
                  themeMode: themeMode,
                  home: const LoginPage(),
                  onGenerateRoute: router.onGenerateRoute,
                  navigatorKey: navigatorKey,
                  scaffoldMessengerKey: messengerKey,
                  builder: (context, child) =>
                      BlocListener<AuthCubit, AuthState>(
                        listener: (context, state) {
                          if (state case AuthAuthenticated(
                            :final user,
                          ) when user.role == UserRole.owner) {
                            context.read<ServiceCubit>().reset();
                            context.read<UtilityRateCubit>().reset();
                            context.read<ServiceCubit>().load();
                            context.read<PropertyCubit>().load();
                            context.read<RoomCubit>().load();
                          } else {
                            context.read<ServiceCubit>().reset();
                            context.read<UtilityRateCubit>().reset();
                            context.read<PropertyCubit>().reset();
                            context.read<RoomCubit>().reset();
                          }
                        },
                        child: BlocListener<AuthCubit, AuthState>(
                          listenWhen: (previous, current) =>
                              ((previous is AuthAuthenticated &&
                                      previous.user.role == UserRole.tenant) ||
                                  previous is AuthTenantPending) &&
                              current is AuthUnauthenticated,
                          listener: (context, state) {
                            final account = context
                                .read<TenantAccountRepository>();
                            if (account is MockTenantAccountRepository) {
                              account.resetSession();
                            }
                            final maintenance = context
                                .read<TenantMaintenanceRepository>();
                            if (maintenance
                                is MockTenantMaintenanceRepository) {
                              maintenance.resetSession();
                            }
                          },
                          child: BlocListener<AuthCubit, AuthState>(
                            listenWhen: (previous, current) =>
                                (previous is AuthAuthenticated ||
                                    previous is AuthTenantPending) &&
                                current is AuthUnauthenticated,
                            listener: (context, state) {
                              navigatorKey.currentState
                                  ?.pushNamedAndRemoveUntil(
                                    AppRoutes.login,
                                    (_) => false,
                                  );
                              if (state case AuthUnauthenticated(
                                errorMessage: final message?,
                              )) {
                                messengerKey.currentState?.showSnackBar(
                                  SnackBar(content: Text(message)),
                                );
                              }
                            },
                            child: child!,
                          ),
                        ),
                      ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _UnavailableTenantDashboardRepository
    implements TenantDashboardRepository {
  const _UnavailableTenantDashboardRepository();

  StateError get _error =>
      StateError('Firebase chưa được khởi tạo cho bảng điều khiển người thuê.');

  @override
  Future<TenantDashboard?> getDashboard(String tenantId) async => throw _error;

  @override
  Future<List<TenantDashboard>> getDashboards(String userDocumentId) async =>
      throw _error;

  @override
  Future<bool> hasLinkedProfile(String userDocumentId) async => throw _error;
}

class _UnavailableOwnerDashboardRepository implements OwnerDashboardRepository {
  const _UnavailableOwnerDashboardRepository();

  @override
  Future<OwnerDashboardSnapshot> getSnapshot() => throw StateError(
    'Firebase chưa được khởi tạo cho bảng điều khiển Owner.',
  );
}

class _UnavailableTenantAccountRepository implements TenantAccountRepository {
  const _UnavailableTenantAccountRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho hồ sơ tài khoản.');

  @override
  Future<TenantProfile> getProfile(String userId) async => throw _error;

  @override
  Future<TenantProfile> updateProfile(TenantProfile profile) async =>
      throw _error;

  @override
  Future<TenantProfile> setNotificationsEnabled(
    String userId,
    bool enabled,
  ) async => throw _error;
}

class _UnavailableNotificationRepository implements NotificationRepository {
  const _UnavailableNotificationRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo thông báo.');

  @override
  Stream<int> watchUnreadCount() => Stream<int>.error(_error);

  @override
  Stream<List<InAppNotification>> watchNotifications() =>
      Stream<List<InAppNotification>>.error(_error);

  @override
  Future<void> markRead(String notificationId) async => throw _error;

  @override
  Future<void> markReadMany(List<String> notificationIds) async => throw _error;

  @override
  Future<void> hide(String notificationId) async => throw _error;

  @override
  Future<void> hideMany(List<String> notificationIds) async => throw _error;
}

class _UnavailableTenantBillRepository implements TenantBillRepository {
  const _UnavailableTenantBillRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho hóa đơn Tenant.');

  @override
  Future<List<TenantBillInvoice>> getInvoices(String tenantId) async =>
      throw _error;

  @override
  Stream<List<TenantBillInvoice>> watchInvoices(String tenantId) =>
      Stream<List<TenantBillInvoice>>.error(_error);
}

class _UnavailableTenantMaintenanceRepository
    implements TenantMaintenanceRepository {
  const _UnavailableTenantMaintenanceRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho yêu cầu sửa chữa.');

  @override
  Future<List<TenantMaintenanceRoom>> getRooms(String tenantId) async =>
      throw _error;

  @override
  Future<List<TenantMaintenanceRequest>> getRequests(String tenantId) async =>
      throw _error;

  @override
  Stream<List<TenantMaintenanceRequest>> watchRequests(String tenantId) =>
      Stream<List<TenantMaintenanceRequest>>.error(_error);

  @override
  Stream<TenantMaintenanceRequest?> watchRequest(
    String tenantId,
    String requestId,
  ) => Stream<TenantMaintenanceRequest?>.error(_error);

  @override
  Future<String> submit(MaintenanceRequestDraft draft) async => throw _error;

  @override
  Future<void> cancelPending(String requestId) async => throw _error;
}

class _UnavailableTenantContractRepository implements TenantContractRepository {
  const _UnavailableTenantContractRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho hợp đồng.');

  @override
  Future<TenantActiveContract?> getActiveContract(String tenantId) async =>
      throw _error;

  @override
  Future<List<TenantActiveContract>> getActiveContracts(
    String userDocumentId,
  ) async => throw _error;

  @override
  Future<TenantContractsOverview> getContracts(String userDocumentId) async =>
      throw _error;
}

class _UnavailableTenantLinkRepository implements TenantLinkRepository {
  const _UnavailableTenantLinkRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo để liên kết.');

  @override
  Future<bool> isTenantLinked(String tenantId) async => throw _error;
  @override
  Future<String> createInvitation(
    String tenantId, {
    String? contractId,
  }) async => throw _error;
  @override
  Future<bool> submitInvitation(String code) async => throw _error;
  @override
  Future<List<Map<String, dynamic>>> invitationsForTenant(
    String tenantId,
  ) async => throw _error;
  @override
  Future<List<Map<String, dynamic>>> requestsForInvitation(
    String invitationId,
  ) async => throw _error;
  @override
  Future<void> approveRequest(
    String invitationId,
    String tenantUid, {
    String? contractId,
  }) async => throw _error;
  @override
  Future<void> cancelInvitation(String invitationId) async => throw _error;
}

class _UnavailableServiceRepository implements ServiceRepository {
  const _UnavailableServiceRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho dịch vụ.');

  @override
  Future<ServiceCatalog> getCatalog() async => throw _error;

  @override
  Future<ServiceItem?> getService(String serviceId) async => throw _error;

  @override
  Future<ServiceItem> saveService(ServiceItem service) async => throw _error;

  @override
  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status) async =>
      throw _error;

  @override
  Future<String> removeOrArchiveService(String serviceId) async => throw _error;
}

class _UnavailableUtilityRateRepository implements UtilityRateRepository {
  const _UnavailableUtilityRateRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho đơn giá tiện ích.');

  @override
  Future<List<UtilityRate>> getRates(String propertyId) async => throw _error;

  @override
  Future<UtilityRate> setRate({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  }) async => throw _error;

  @override
  Future<String> removeOrArchiveRate({
    required String propertyId,
    required String rateId,
  }) async => throw _error;
}

class _UnavailableOwnerInvoiceRepository
    implements OwnerBillRepository, InvoiceCreationRepository {
  const _UnavailableOwnerInvoiceRepository();

  StateError get _error =>
      StateError('Firestore chưa được khởi tạo cho hóa đơn Owner.');

  @override
  Future<OwnerBillDirectory> getDirectory() async => throw _error;

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async => throw _error;

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) =>
      Stream<OwnerInvoice?>.error(_error);

  @override
  Future<void> deleteInvoice(
    String invoiceId, {
    required String reason,
  }) async => throw _error;

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async => throw _error;

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) async => throw _error;

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async =>
      throw _error;

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) async => throw _error;
}

class _UnavailablePayosPaymentRepository implements PayosPaymentRepository {
  const _UnavailablePayosPaymentRepository();

  StateError get _error => StateError('Backend thanh toán chưa được khởi tạo.');

  @override
  Future<PayosOwnerChannel> getOwnerChannel() async => throw _error;
  @override
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) async => throw _error;
  @override
  Future<PayosOwnerChannel> setEnabled(bool enabled) async => throw _error;
  @override
  Future<void> disconnect() async => throw _error;
  @override
  Future<PayosCheckout> createCheckout(String invoiceId) async => throw _error;
  @override
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId) async =>
      throw _error;
  @override
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId) async =>
      throw _error;
}

class _UnavailableContractPdfGenerationRepository
    implements ContractPdfGenerationRepository {
  const _UnavailableContractPdfGenerationRepository();

  @override
  Future<GeneratedContractPdf> generate({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides = const {},
  }) async => throw StateError(
    'Backend tạo PDF hợp đồng chưa được khởi tạo cho môi trường này.',
  );
}
