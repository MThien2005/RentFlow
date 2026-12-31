import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_header.dart';
import '../../domain/entities/tenant_bill_invoice.dart';
import '../bloc/tenant_bill_cubit.dart';
import '../widgets/tenant_bill_widgets.dart';

class TenantBillListPage extends StatelessWidget {
  const TenantBillListPage({super.key});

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
          'Quản lý hóa đơn',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final tenantId = context.read<AuthCubit>().currentUser?.id;
          if (tenantId != null) {
            await context.read<TenantBillCubit>().watch(tenantId);
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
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
                    child: BlocBuilder<TenantBillCubit, TenantBillState>(
                      builder: (context, state) => switch (state) {
                        TenantBillLoading() => const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        TenantBillFailure() => Column(
                          children: [
                            const Text('Không thể tải danh sách hóa đơn.'),
                            TextButton(
                              onPressed: () =>
                                  context.read<TenantBillCubit>().watch(
                                    context.read<AuthCubit>().currentUser!.id,
                                  ),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                        TenantBillLoaded() => _loaded(context, state),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 2),
    );
  }

  Widget _loaded(BuildContext context, TenantBillLoaded state) {
    final cubit = context.read<TenantBillCubit>();
    final tabs = <(String, TenantBillFilter)>[
      ('Tất cả', null),
      ('Đã thanh toán', TenantBillStatus.paid),
      ('Chưa thanh toán', TenantBillStatus.unpaid),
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
            child: Center(child: Text('Chưa có hóa đơn nào.')),
          )
        else
          for (final invoice in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TenantBillTile(
                invoice: invoice,
                onTap: () => Navigator.of(
                  context,
                ).pushNamed(AppRoutes.tenantBillDetail, arguments: invoice),
              ),
            ),
      ],
    );
  }
}
