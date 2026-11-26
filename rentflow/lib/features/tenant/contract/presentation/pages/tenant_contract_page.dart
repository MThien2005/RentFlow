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
                  child: BlocBuilder<TenantContractCubit, TenantContractState>(
                    builder: (context, state) => switch (state) {
                      TenantContractLoading() => const Padding(
                        padding: EdgeInsets.all(40),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      TenantContractEmpty() => Padding(
                        padding: const EdgeInsets.all(40),
                        child: Center(
                          child: Text(
                            'Bạn chưa có hợp đồng đang hiệu lực.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ),
                      TenantContractFailure() => Column(
                        children: [
                          const Text('Không tìm thấy hợp đồng đang hiệu lực.'),
                          TextButton(
                            onPressed: () =>
                                context.read<TenantContractCubit>().load(
                                  context.read<AuthCubit>().currentUser!.id,
                                ),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                      TenantContractLoaded(:final contract) =>
                        TenantContractDetailCard(
                          contract: contract,
                          onViewDetail: () => Navigator.of(context).pushNamed(
                            AppRoutes.tenantContractDetail,
                            arguments: contract,
                          ),
                          onDownload: () =>
                              showTenantPlaceholder(context, 'Tải hợp đồng'),
                        ),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 1),
    );
  }
}
