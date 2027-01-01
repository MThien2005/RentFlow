import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../../core/utils/vn_format.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../bill/presentation/widgets/tenant_bill_widgets.dart';
import '../../../contract/presentation/widgets/tenant_contract_card.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_header.dart';
import '../../domain/entities/tenant_maintenance.dart';
import '../bloc/tenant_maintenance_list_cubit.dart';
import '../widgets/maintenance_form_widgets.dart';
import '../widgets/maintenance_status_badge.dart';

class TenantMaintenanceListPage extends StatelessWidget {
  const TenantMaintenanceListPage({super.key});

  String _tenantId(BuildContext context) =>
      context.read<AuthCubit>().currentUser!.id;

  Future<void> _create(BuildContext context) async {
    final cubit = context.read<TenantMaintenanceListCubit>();
    final tenantId = _tenantId(context);
    await Navigator.of(context).pushNamed(AppRoutes.tenantMaintenanceCreate);
    await cubit.load(tenantId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: Text(
          'Yêu cầu sửa chữa',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TenantBanner(
                  child: SizedBox(
                    height:
                        kToolbarHeight +
                        MediaQuery.viewPaddingOf(context).top +
                        110,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TenantGradientButton(
                        label: 'Tạo yêu cầu mới',
                        icon: Icons.add_rounded,
                        onPressed: () => _create(context),
                      ),
                      const SizedBox(height: 14),
                      BlocBuilder<
                        TenantMaintenanceListCubit,
                        MaintenanceListState
                      >(
                        builder: (context, state) => switch (state) {
                          MaintenanceListLoading() => const Padding(
                            padding: EdgeInsets.all(40),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                          MaintenanceListFailure() => Column(
                            children: [
                              const Text('Không thể tải danh sách yêu cầu.'),
                              TextButton(
                                onPressed: () => context
                                    .read<TenantMaintenanceListCubit>()
                                    .load(_tenantId(context)),
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                          MaintenanceListLoaded() => _loaded(context, state),
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 3),
    );
  }

  Widget _loaded(BuildContext context, MaintenanceListLoaded state) {
    final cubit = context.read<TenantMaintenanceListCubit>();
    const tabs = [
      ('Tất cả', MaintenanceFilter.all),
      ('Đang xử lý', MaintenanceFilter.inProgress),
      ('Đã hoàn thành', MaintenanceFilter.completed),
    ];
    final visible = state.visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              for (final tab in tabs) ...[
                TenantBillFilterChip(
                  label: '${tab.$1} (${state.count(tab.$2)})',
                  selected: state.filter == tab.$2,
                  onTap: () => cubit.select(tab.$2),
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Chưa có yêu cầu nào.')),
          )
        else
          for (final request in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RequestTile(
                request: request,
                onTap: () => Navigator.of(context).pushNamed(
                  AppRoutes.tenantMaintenanceDetail,
                  arguments: request.id,
                ),
              ),
            ),
      ],
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request, required this.onTap});

  final TenantMaintenanceRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: TenantPanel(
        padding: const EdgeInsets.all(10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inline = constraints.maxWidth >= 330;
            final badge = MaintenanceStatusBadge(status: request.status);
            return Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(request.issueType.icon, color: colors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatDate(request.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (!inline) ...[const SizedBox(height: 6), badge],
                    ],
                  ),
                ),
                if (inline) ...[const SizedBox(width: 8), badge],
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
