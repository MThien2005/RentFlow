import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/router/app_routes.dart';
import '../../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_header.dart';
import '../../domain/entities/tenant_profile.dart';
import '../bloc/tenant_account_cubit.dart';
import '../widgets/tenant_account_widgets.dart';

class TenantAccountPage extends StatelessWidget {
  const TenantAccountPage({super.key});

  String _userId(BuildContext context) =>
      context.read<AuthCubit>().currentUser!.id;

  Future<void> _open(BuildContext context, String route) async {
    final cubit = context.read<TenantAccountCubit>();
    final userId = _userId(context);
    await Navigator.of(context).pushNamed(route);
    if (context.mounted && !cubit.isClosed) cubit.load(userId);
  }

  Future<void> _signOut(BuildContext context) =>
      context.read<AuthCubit>().signOut();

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
      ),
      body: BlocBuilder<TenantAccountCubit, TenantAccountState>(
        builder: (context, state) {
          final profile = state.profile;
          if (profile == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.status == TenantAccountStatus.failure) ...[
                      Text(state.message ?? 'Không thể tải hồ sơ.'),
                      TextButton(
                        onPressed: () => context
                            .read<TenantAccountCubit>()
                            .load(_userId(context)),
                        child: const Text('Thử lại'),
                      ),
                    ] else
                      const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    _signOutButton(context),
                  ],
                ),
              ),
            );
          }
          return _content(context, profile);
        },
      ),
      bottomNavigationBar: const TenantBottomNav(selectedIndex: 4),
    );
  }

  Widget _content(BuildContext context, TenantProfile profile) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    void soon(String feature) => showTenantPlaceholder(context, feature);
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.tenantLink),
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Liên kết hồ sơ thuê'),
                ),
              ),
              TenantBanner(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    kToolbarHeight + MediaQuery.viewPaddingOf(context).top + 8,
                    16,
                    36,
                  ),
                  child: Row(
                    children: [
                      TenantAvatar(
                        path: profile.avatarPath,
                        size: 84,
                        onCameraTap: profile.avatarEditable
                            ? () => _open(context, AppRoutes.tenantProfileEdit)
                            : null,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.fullName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: .18),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.person_outline_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Người thuê',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TenantAccountGroup(
                      children: [
                        TenantAccountRow(
                          icon: Icons.person_outline_rounded,
                          label: 'Thông tin cá nhân',
                          onTap: () =>
                              _open(context, AppRoutes.tenantProfileEdit),
                        ),
                        TenantAccountRow(
                          icon: Icons.lock_outline_rounded,
                          label: 'Đổi mật khẩu',
                          onTap: () => soon('Đổi mật khẩu'),
                        ),
                        TenantAccountRow(
                          icon: Icons.credit_card_rounded,
                          label: 'Phương thức thanh toán',
                          onTap: () => soon('Phương thức thanh toán'),
                        ),
                        TenantAccountRow(
                          icon: Icons.notifications_none_rounded,
                          label: 'Thông báo',
                          value: profile.notificationsEnabled == null
                              ? 'Chưa kết nối'
                              : null,
                          switchValue: profile.notificationsEnabled,
                          onSwitch: profile.notificationsEnabled == null
                              ? null
                              : context
                                    .read<TenantAccountCubit>()
                                    .setNotifications,
                        ),
                        TenantAccountRow(
                          icon: Icons.settings_outlined,
                          label: 'Cài đặt',
                          onTap: () => _open(context, AppRoutes.tenantSettings),
                        ),
                        TenantAccountRow(
                          icon: Icons.help_outline_rounded,
                          label: 'Trợ giúp & hỗ trợ',
                          onTap: () => soon('Trợ giúp & hỗ trợ'),
                        ),
                        TenantAccountRow(
                          icon: Icons.info_outline_rounded,
                          label: 'Giới thiệu RentFlow',
                          onTap: () => soon('Giới thiệu RentFlow'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _signOutButton(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _signOutButton(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return OutlinedButton.icon(
      onPressed: () => _signOut(context),
      icon: const Icon(Icons.logout_rounded),
      label: const Text('Đăng xuất'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        foregroundColor: error,
        side: BorderSide(color: error),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
