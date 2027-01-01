import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../auth/presentation/widgets/rentflow_logo.dart';
import '../../../dashboard_owner/presentation/widgets/owner_bottom_navigation.dart';
import '../../../manager/dashboard/presentation/widgets/manager_shell_widgets.dart';
import '../../domain/entities/service_records.dart';
import '../bloc/service_cubit.dart';
import '../bloc/service_state.dart';
import '../widgets/service_card.dart';
import '../widgets/service_filter_sheet.dart';
import '../widgets/service_search_bar.dart';

class ServiceListPage extends StatelessWidget {
  const ServiceListPage({this.managerMode = false, super.key});

  final bool managerMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.colorScheme.surface,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          bottom: false,
          child: BlocBuilder<ServiceCubit, ServiceState>(
            builder: (context, state) {
              if (state.catalog == null && state.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (state.catalog == null && state.errorMessage != null) {
                return _LoadFailure(message: state.errorMessage!);
              }

              final services = state.filteredServices;
              return RefreshIndicator(
                onRefresh: () => context.read<ServiceCubit>().load(),
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      sliver: SliverToBoxAdapter(
                        child: _ServiceHeader(
                          onNotifications: () =>
                              Navigator.of(context).pushNamed(
                                managerMode
                                    ? AppRoutes.managerNotifications
                                    : AppRoutes.notifications,
                              ),
                          onProfile: () => Navigator.of(context).pushNamed(
                            managerMode
                                ? AppRoutes.managerAccount
                                : AppRoutes.profile,
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dịch vụ',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontFamily: RentFlowTypography.display,
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Quản lý các dịch vụ tính phí cho phòng thuê',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 17),
                            ServiceSearchBar(
                              onChanged: context.read<ServiceCubit>().search,
                              hasFilters: state.billingFilter != null,
                              onFilter: () => showServiceFilterSheet(
                                context,
                                current: state.billingFilter,
                                onApply: context
                                    .read<ServiceCubit>()
                                    .setBillingFilter,
                              ),
                            ),
                            const SizedBox(height: 13),
                            _StatusTabs(state: state),
                            const SizedBox(height: 15),
                          ],
                        ),
                      ),
                    ),
                    if (services.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyResults(
                          isFiltered:
                              state.searchQuery.isNotEmpty ||
                              state.billingFilter != null ||
                              state.statusFilter != ServiceStatusFilter.all,
                          onClear: () {
                            context.read<ServiceCubit>()
                              ..search('')
                              ..setStatusFilter(ServiceStatusFilter.all)
                              ..setBillingFilter(null);
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final service = services[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: ServiceCard(
                                service: service,
                                onTap: () => _openAndRefresh(
                                  context,
                                  managerMode
                                      ? AppRoutes.managerServiceDetail
                                      : AppRoutes.serviceDetails,
                                  service.id,
                                ),
                                onEdit: () => _openAndRefresh(
                                  context,
                                  managerMode
                                      ? AppRoutes.managerServiceEdit
                                      : AppRoutes.serviceEdit,
                                  service.id,
                                ),
                                onToggleStatus: () =>
                                    _toggleStatus(context, service),
                              ),
                            );
                          }, childCount: services.length),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        floatingActionButton: Semantics(
          button: true,
          label: 'Tạo dịch vụ',
          child: FloatingActionButton.small(
            tooltip: 'Tạo dịch vụ',
            onPressed: () async {
              await Navigator.of(context).pushNamed<ServiceItem>(
                managerMode
                    ? AppRoutes.managerServiceAdd
                    : AppRoutes.serviceAdd,
              );
              if (managerMode && context.mounted) {
                await context.read<ServiceCubit>().load();
              }
            },
            child: const Icon(Icons.add_rounded, size: 26),
          ),
        ),
        bottomNavigationBar: managerMode
            ? const ManagerBottomNavigation(selectedIndex: 0)
            : const OwnerBottomNavigation(selectedIndex: 3),
      ),
    );
  }

  Future<void> _toggleStatus(BuildContext context, ServiceItem service) async {
    final nextStatus = service.status == ServiceStatus.active
        ? ServiceStatus.paused
        : ServiceStatus.active;
    try {
      await context.read<ServiceCubit>().changeStatus(service.id, nextStatus);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${service.name}: ${nextStatus.label}.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chưa thể cập nhật dịch vụ: $error')),
      );
    }
  }

  Future<void> _openAndRefresh(
    BuildContext context,
    String route,
    String id,
  ) async {
    await Navigator.of(context).pushNamed<void>(route, arguments: id);
    if (managerMode && context.mounted) {
      await context.read<ServiceCubit>().load();
    }
  }
}

class _ServiceHeader extends StatelessWidget {
  const _ServiceHeader({
    required this.onNotifications,
    required this.onProfile,
  });

  final VoidCallback onNotifications;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(child: RentFlowLogo(size: 42, lightOnDark: isDark)),
        IconButton(
          tooltip: 'Thông báo',
          onPressed: onNotifications,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.notifications_none_rounded,
                color: theme.colorScheme.onSurface,
              ),
              const Positioned(
                right: -2,
                top: -2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFEF4350),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(width: 8, height: 8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        InkResponse(
          onTap: onProfile,
          radius: 25,
          child: Tooltip(
            message: 'Tài khoản',
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: .18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_rounded,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusTabs extends StatelessWidget {
  const _StatusTabs({required this.state});

  final ServiceState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useHorizontalScroll =
            constraints.maxWidth < 270 || textScale > 1.3;
        final tabs = Row(
          children: [
            for (
              var index = 0;
              index < ServiceStatusFilter.values.length;
              index++
            )
              Expanded(
                flex: switch (index) {
                  0 => 3,
                  1 => 4,
                  _ => 3,
                },
                child: Padding(
                  padding: EdgeInsets.only(
                    right: index == ServiceStatusFilter.values.length - 1
                        ? 0
                        : 7,
                  ),
                  child: _StatusTab(
                    label:
                        '${_label(ServiceStatusFilter.values[index])} '
                        '(${state.countFor(ServiceStatusFilter.values[index])})',
                    selected:
                        state.statusFilter == ServiceStatusFilter.values[index],
                    textColor:
                        state.statusFilter == ServiceStatusFilter.values[index]
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                    fill:
                        state.statusFilter == ServiceStatusFilter.values[index]
                        ? colors.primary
                        : colors.surface,
                    border:
                        state.statusFilter == ServiceStatusFilter.values[index]
                        ? colors.primary
                        : colors.outlineVariant,
                    onTap: () => context.read<ServiceCubit>().setStatusFilter(
                      ServiceStatusFilter.values[index],
                    ),
                  ),
                ),
              ),
          ],
        );

        if (!useHorizontalScroll) return tabs;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: 360, child: tabs),
        );
      },
    );
  }

  String _label(ServiceStatusFilter filter) => switch (filter) {
    ServiceStatusFilter.all => 'Tất cả',
    ServiceStatusFilter.active => 'Đang áp dụng',
    ServiceStatusFilter.paused => 'Tạm dừng',
  };
}

class _StatusTab extends StatelessWidget {
  const _StatusTab({
    required this.label,
    required this.selected,
    required this.textColor,
    required this.fill,
    required this.border,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color textColor;
  final Color fill;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.isFiltered, required this.onClear});

  final bool isFiltered;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 38,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              isFiltered ? 'Không tìm thấy dịch vụ phù hợp' : 'Chưa có dịch vụ',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (isFiltered) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onClear, child: const Text('Xóa bộ lọc')),
            ],
          ],
        ),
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.read<ServiceCubit>().load(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}
