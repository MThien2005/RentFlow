import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/data/repositories/mock_auth_repository.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/domain/usecases/sign_in_with_credentials.dart';
import '../features/auth/domain/usecases/sign_out.dart';
import '../features/auth/presentation/bloc/auth_cubit.dart';
import '../features/dashboard_owner/data/repositories/mock_owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/repositories/owner_dashboard_repository.dart';
import '../features/dashboard_owner/domain/usecases/get_owner_dashboard.dart';
import '../features/dashboard_owner/presentation/bloc/owner_dashboard_cubit.dart';
import '../features/property/data/repositories/mock_property_repository.dart';
import '../features/property/domain/repositories/property_repository.dart';
import '../features/property/presentation/bloc/property_cubit.dart';
import '../features/room/data/datasources/mock_room_data_source.dart';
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
import 'router/app_router.dart';
import 'theme/app_theme.dart';
import 'theme/app_theme_cubit.dart';

class RentFlowApp extends StatelessWidget {
  const RentFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>(create: (_) => MockAuthRepository()),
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
        RepositoryProvider<PropertyRepository>(
          create: (context) => MockPropertyRepository(
            dataSource: context.read<MockRoomDataSource>(),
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
            ),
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
                PropertyCubit(context.read<PropertyRepository>())..load(),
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
                );
              },
            );
          },
        ),
      ),
    );
  }
}
