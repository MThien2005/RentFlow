import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../app/theme/app_theme_cubit.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../bloc/tenant_account_cubit.dart';
import '../widgets/tenant_account_widgets.dart';

class TenantSettingsPage extends StatelessWidget {
  const TenantSettingsPage({super.key});

  static const appVersion = '1.0.0';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void soon(String feature) => showTenantPlaceholder(context, feature);
    final dark = context.watch<AppThemeCubit>().state != ThemeMode.light;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Cài đặt',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TenantAccountGroup(
                    title: 'Tài khoản',
                    children: [
                      TenantAccountRow(
                        icon: Icons.lock_outline_rounded,
                        label: 'Đổi mật khẩu',
                        onTap: () => soon('Đổi mật khẩu'),
                      ),
                      TenantAccountRow(
                        icon: Icons.devices_rounded,
                        label: 'Quản lý thiết bị đăng nhập',
                        onTap: () => soon('Quản lý thiết bị đăng nhập'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BlocBuilder<TenantAccountCubit, TenantAccountState>(
                    builder: (context, state) => TenantAccountGroup(
                      title: 'Ứng dụng',
                      children: [
                        TenantAccountRow(
                          icon: Icons.language_rounded,
                          label: 'Ngôn ngữ',
                          value: 'Tiếng Việt',
                          onTap: () => soon('Chọn ngôn ngữ'),
                        ),
                        TenantAccountRow(
                          icon: dark
                              ? Icons.dark_mode_outlined
                              : Icons.light_mode_outlined,
                          label: 'Giao diện',
                          value: dark ? 'Tối' : 'Sáng',
                          onTap: () =>
                              context.read<AppThemeCubit>().toggleTheme(),
                        ),
                        if (state.profile != null)
                          TenantAccountRow(
                            icon: Icons.notifications_none_rounded,
                            label: 'Thông báo',
                            switchValue: state.profile!.notificationsEnabled,
                            onSwitch: context
                                .read<TenantAccountCubit>()
                                .setNotifications,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TenantAccountGroup(
                    title: 'Thông tin',
                    children: [
                      TenantAccountRow(
                        icon: Icons.description_outlined,
                        label: 'Điều khoản sử dụng',
                        onTap: () => soon('Điều khoản sử dụng'),
                      ),
                      TenantAccountRow(
                        icon: Icons.verified_user_outlined,
                        label: 'Chính sách bảo mật',
                        onTap: () => soon('Chính sách bảo mật'),
                      ),
                      const TenantAccountRow(
                        icon: Icons.info_outline_rounded,
                        label: 'Phiên bản ứng dụng',
                        value: 'v$appVersion',
                        onTap: null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
