import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../features/auth/presentation/bloc/auth_cubit.dart';
import '../../features/auth/presentation/bloc/auth_state.dart';
import '../../features/auth/domain/entities/auth_user.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import '../../features/dashboard_owner/presentation/pages/owner_placeholder_page.dart';
import '../../features/property/presentation/pages/property_detail_page.dart';
import '../../features/property/presentation/pages/property_management_page.dart';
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
import 'app_routes.dart';
import 'owner_route_arguments.dart';
import 'owner_sections.dart';

class AppRouter {
  const AppRouter({required this.authCubit});

  final AuthCubit authCubit;

  Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final routeName = settings.name ?? AppRoutes.login;
    if (routeName == AppRoutes.login) {
      return _page(settings, (_) => const LoginPage());
    }

    if (authCubit.state is! AuthAuthenticated ||
        authCubit.currentUser?.role != UserRole.owner) {
      return _page(
        RouteSettings(name: AppRoutes.login),
        (_) => const LoginPage(),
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
    if (routeName == AppRoutes.services) {
      return _page(settings, (_) => const ServiceListPage());
    }
    if (routeName == AppRoutes.serviceAdd) {
      return _page(settings, (_) => const AddServicePage());
    }
    if (routeName == AppRoutes.serviceScope) {
      final draft = settings.arguments;
      if (draft is ServiceDraft) {
        return _page(settings, (_) => ServiceScopePage(draft: draft));
      }
    }
    if (routeName == AppRoutes.serviceComplete) {
      final serviceId = settings.arguments;
      return _page(
        settings,
        (_) => ServiceCompletePage(
          serviceId: serviceId is String ? serviceId : '',
        ),
      );
    }
    if (routeName == AppRoutes.serviceDetails) {
      final serviceId = settings.arguments;
      return _page(
        settings,
        (_) =>
            ServiceDetailPage(serviceId: serviceId is String ? serviceId : ''),
      );
    }
    if (routeName == AppRoutes.serviceEdit) {
      final serviceId = settings.arguments;
      return _page(
        settings,
        (_) => EditServicePage(serviceId: serviceId is String ? serviceId : ''),
      );
    }

    final user = authCubit.currentUser!;
    final section =
        OwnerSections.byRoute[routeName] ??
        const OwnerSection(
          route: '/owner/not-found',
          title: 'Không tìm thấy trang',
          description: 'Đường dẫn này chưa được khai báo trong RentFlow.',
          icon: Icons.error_outline_rounded,
        );
    return _page(
      settings,
      (context) => OwnerPlaceholderPage(
        section: section,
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

  Route<dynamic> _page(RouteSettings settings, WidgetBuilder builder) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoPageRoute<void>(settings: settings, builder: builder);
    }
    return MaterialPageRoute<void>(settings: settings, builder: builder);
  }
}
