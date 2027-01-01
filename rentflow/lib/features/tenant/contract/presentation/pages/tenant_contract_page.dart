import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_header.dart';
import '../bloc/tenant_contract_cubit.dart';
import '../widgets/tenant_contract_card.dart';

class TenantContractPage extends StatelessWidget {
  const TenantContractPage({super.key});

  Future<void> _openLink(BuildContext context) async {
    final cubit = context.read<TenantContractCubit>();
    final userId = context.read<AuthCubit>().currentUser!.id;
    await Navigator.of(context).pushNamed(AppRoutes.tenantLink);
    if (context.mounted) await cubit.load(userId);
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
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Hợp đồng',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<TenantContractCubit>().load(
          context.read<AuthCubit>().currentUser!.id,
        ),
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
                    child: BlocBuilder<TenantContractCubit, TenantContractState>(
                      builder: (context, state) => switch (state) {
                        TenantContractLoading() => const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        TenantContractEmpty() => Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            children: [
                              Text(
                                'Bạn chưa có hợp đồng. Liên kết hợp đồng mới để tiếp tục sử dụng RentFlow.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge,
                              ),
                              const SizedBox(height: 16),
                              _linkNewContractButton(context),
                            ],
                          ),
                        ),
                        TenantContractUnlinked() => Column(
                          children: [
                            const Text(
                              'Tài khoản chưa có hồ sơ thuê được liên kết.',
                            ),
                            const SizedBox(height: 12),
                            _linkNewContractButton(context),
                          ],
                        ),
                        TenantContractFailure() => Column(
                          children: [
                            const Text(
                              'Không thể tải hợp đồng. Vui lòng thử lại.',
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.read<TenantContractCubit>().load(
                                    context.read<AuthCubit>().currentUser!.id,
                                  ),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                        TenantContractLoaded(:final contracts) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _linkNewContractButton(context),
                            const SizedBox(height: 16),
                            for (final contract in contracts)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TenantContractDetailCard(
                                  contract: contract,
                                  onViewDetail: () =>
                                      Navigator.of(context).pushNamed(
                                        AppRoutes.tenantContractDetail,
                                        arguments: contract,
                                      ),
                                  onDownload: () => showTenantPlaceholder(
                                    context,
                                    'Tải hợp đồng',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 1),
    );
  }

  Widget _linkNewContractButton(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: FilledButton.icon(
      onPressed: () => _openLink(context),
      icon: const Icon(Icons.link_rounded),
      label: const Text('Liên kết hợp đồng mới'),
    ),
  );
}
