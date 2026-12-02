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
import '../features/dashboard_owner/data/repositories/mock_owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/repositories/owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/usecases/get_owner_dashboard.dart';
import '../features/dashboard_owner/presentation/bloc/owner_dashboard_cubit.dart';
import '../features/property/data/repositories/firestore_property_repository.dart';
import '../features/property/domain/repositories/property_repository.dart';
import '../features/property/presentation/bloc/property_cubit.dart';
import '../features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import '../features/assignment/domain/repositories/manager_assignment_repository.dart';
import '../features/bill/data/repositories/mock_owner_bill_repository.dart';
import '../features/bill/domain/repositories/owner_bill_repository.dart';
import '../features/contract/data/repositories/mock_owner_contract_repository.dart';
import '../features/contract/domain/repositories/owner_contract_repository.dart';
import '../features/maintenance/data/repositories/mock_owner_maintenance_repository.dart';
import '../features/maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../features/renter/data/repositories/mock_renter_repository.dart';
import '../features/renter/domain/repositories/renter_repository.dart';
import '../features/room/data/datasources/mock_room_data_source.dart';
import '../features/room/data/datasources/firestore_room_data_source.dart';
import '../features/room/data/repositories/mock_room_repository.dart';
import '../features/room/domain/repositories/room_repository.dart';
import '../features/room/presentation/bloc/room_cubit.dart';
import '../features/service/data/datasources/mock_service_data_source.dart';
import '../features/service/data/repositories/mock_service_repository.dart';
import '../features/service/domain/repositories/service_repository.dart';
import '../features/service/domain/usecases/get_service_catalog.dart';
import '../features/service/domain/usecases/save_service.dart';
import '../features/service/domain/usecases/set_service_status.dart';
import '../features/service/presentation/bloc/service_cubit.dart';
import '../features/tenant/maintenance/data/repositories/mock_tenant_maintenance_repository.dart';
import '../features/tenant/maintenance/domain/repositories/tenant_maintenance_repository.dart';
import '../features/tenant/account/data/repositories/mock_tenant_account_repository.dart';
import '../features/tenant/account/domain/repositories/tenant_account_repository.dart';
import '../features/tenant/bill/data/repositories/mock_tenant_bill_repository.dart';
import '../features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import '../features/tenant/contract/data/repositories/mock_tenant_contract_repository.dart';
import '../features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import '../features/tenant/dashboard/data/repositories/mock_tenant_dashboard_repository.dart';
import '../features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';
import 'theme/app_theme.dart';
import 'theme/app_theme_cubit.dart';

class RentFlowApp extends StatelessWidget {
  const RentFlowApp({
    this.authRepository,
    this.propertyRepositoryBuilder,
    this.restoreSession = true,
    super.key,
  });

  final AuthRepository? authRepository;
  final PropertyRepository Function(BuildContext)? propertyRepositoryBuilder;
  final bool restoreSession;

  @override
  Widget build(BuildContext context) {
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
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
          create: (_) => MockTenantAccountRepository(),
        ),
        RepositoryProvider<TenantBillRepository>(
          create: (_) => MockTenantBillRepository(),
        ),
        RepositoryProvider<TenantContractRepository>(
          create: (_) => MockTenantContractRepository(),
        ),
        RepositoryProvider<TenantMaintenanceRepository>(
          create: (context) => MockTenantMaintenanceRepository(
            context.read<TenantContractRepository>(),
          ),
        ),
        RepositoryProvider<TenantDashboardRepository>(
          create: (_) => MockTenantDashboardRepository(),
        ),
        RepositoryProvider<OwnerDashboardRepository>(
          create: (_) => MockOwnerDashboardRepository(),
        ),
        RepositoryProvider<MockRoomDataSource>(
          create: (_) => MockRoomDataSource(),
        ),
        RepositoryProvider<RoomRepository>(
          create: (context) => MockRoomRepository(
            dataSource: context.read<MockRoomDataSource>(),
          ),
        ),
        RepositoryProvider<RenterRepository>(
          create: (context) => MockRenterRepository(
            roomRepository: context.read<RoomRepository>(),
          ),
        ),
        RepositoryProvider<ManagerAssignmentRepository>(
          create: (context) => MockManagerAssignmentRepository(
            roomRepository: context.read<RoomRepository>(),
          ),
        ),
        RepositoryProvider<OwnerBillRepository>(
          create: (context) => MockOwnerBillRepository(
            roomRepository: context.read<RoomRepository>(),
          ),
        ),
        RepositoryProvider<OwnerContractRepository>(
          create: (context) => MockOwnerContractRepository(
            roomRepository: context.read<RoomRepository>(),
            renterRepository: context.read<RenterRepository>(),
          ),
        ),
        RepositoryProvider<OwnerMaintenanceRepository>(
          create: (context) => MockOwnerMaintenanceRepository(
            roomRepository: context.read<RoomRepository>(),
          ),
        ),
        RepositoryProvider<PropertyRepository>(
          create: (context) =>
              propertyRepositoryBuilder?.call(context) ??
              FirestorePropertyRepository(
                FirestoreRoomDataSource(
                  FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
                  FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
                ),
              ),
        ),
        RepositoryProvider<MockServiceDataSource>(
          create: (_) => MockServiceDataSource(),
        ),
        RepositoryProvider<ServiceRepository>(
          create: (context) => MockServiceRepository(
            roomRepository: context.read<RoomRepository>(),
            dataSource: context.read<MockServiceDataSource>(),
          ),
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
            )..load(),
          ),
          BlocProvider(
            create: (context) =>
                RoomCubit(context.read<RoomRepository>())..load(),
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
            )..load(),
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
                            context.read<PropertyCubit>().load();
                          } else {
                            context.read<PropertyCubit>().reset();
                          }
                        },
                        child: BlocListener<AuthCubit, AuthState>(
                          listenWhen: (previous, current) =>
                              (previous is AuthAuthenticated ||
                                  previous is AuthTenantPending) &&
                              current is AuthUnauthenticated,
                          listener: (context, state) {
                            navigatorKey.currentState?.pushNamedAndRemoveUntil(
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
                );
              },
            );
          },
        ),
      ),
    );
  }
}
