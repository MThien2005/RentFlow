import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../auth/domain/entities/auth_user.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../domain/entities/owner_dashboard_snapshot.dart';
import '../bloc/owner_dashboard_cubit.dart';
import '../bloc/owner_dashboard_state.dart';
import '../widgets/owner_bottom_navigation.dart';
import '../widgets/owner_dashboard_header.dart';
import '../widgets/owner_metrics_grid.dart';
import '../widgets/owner_quick_actions.dart';
import '../widgets/owner_work_section.dart';
import '../widgets/revenue_summary_card.dart';
import '../../../notifications/domain/repositories/notification_repository.dart';

class OwnerDashboardPage extends StatefulWidget {
  const OwnerDashboardPage({super.key});

  @override
  State<OwnerDashboardPage> createState() => _OwnerDashboardPageState();
}

class _OwnerDashboardPageState extends State<OwnerDashboardPage> {
  String? _requestedOwnerUid;

  void _loadForOwner(AuthUser? user) {
    if (user == null ||
        user.role != UserRole.owner ||
        _requestedOwnerUid == user.id) {
      return;
    }
    _requestedOwnerUid = user.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<OwnerDashboardCubit>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final user = context.select<AuthCubit, AuthUser?>(
          (cubit) => cubit.currentUser,
        );
        _loadForOwner(user);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: theme.colorScheme.surface,
            systemNavigationBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: BlocBuilder<OwnerDashboardCubit, OwnerDashboardState>(
              builder: (context, state) {
                if (user == null) return const _ExpiredSession();
                return switch (state) {
                  OwnerDashboardLoaded(:final snapshot) => _DashboardContent(
                    user: user,
                    snapshot: snapshot,
                  ),
                  OwnerDashboardLoading() => Center(
                    child: CircularProgressIndicator(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  OwnerDashboardFailure(:final message) => _LoadFailure(
                    message: message,
                  ),
                };
              },
            ),
            bottomNavigationBar: const OwnerBottomNavigation(selectedIndex: 0),
          ),
        );
      },
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({required this.user, required this.snapshot});

  final AuthUser user;
  final OwnerDashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      backgroundColor: Theme.of(context).colorScheme.surface,
      onRefresh: () => context.read<OwnerDashboardCubit>().load(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: StreamBuilder<int>(
              stream: context.read<NotificationRepository>().watchUnreadCount(),
              builder: (context, notificationSnapshot) => OwnerDashboardHeader(
                user: user,
                notificationCount: notificationSnapshot.data ?? 0,
                onNotifications: () =>
                    Navigator.of(context).pushNamed(AppRoutes.notifications),
                onProfile: () =>
                    Navigator.of(context).pushNamed(AppRoutes.profile),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 26),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OwnerMetricsGrid(snapshot: snapshot),
                      const SizedBox(height: 17),
                      RevenueSummaryCard(snapshot: snapshot),
                      const SizedBox(height: 23),
                      OwnerWorkSection(
                        tasks: snapshot.tasks,
                        taskCount: snapshot.openTaskCount,
                      ),
                      const SizedBox(height: 23),
                      const OwnerQuickActions(),
                      const SizedBox(height: 18),
                      Text(
                        'Số liệu minh họa cho tài khoản demo',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 34),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => context.read<OwnerDashboardCubit>().load(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiredSession extends StatelessWidget {
  const _ExpiredSession();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        onPressed: () => Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false),
        child: const Text('Phiên đăng nhập đã hết hạn · Đăng nhập lại'),
      ),
    );
  }
}
