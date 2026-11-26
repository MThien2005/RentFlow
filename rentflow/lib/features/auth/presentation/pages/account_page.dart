import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_theme_cubit.dart';
import '../../domain/entities/auth_user.dart';
import '../widgets/account_info_card.dart';
import '../widgets/account_profile_card.dart';
import '../widgets/account_role_card.dart';
import '../widgets/account_section.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({required this.user, required this.onSignOut, super.key});

  final AuthUser user;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isIOS = theme.platform == TargetPlatform.iOS;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: colors.surface,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: isIOS
          ? CupertinoTheme(
              data: CupertinoThemeData(
                brightness: theme.brightness,
                primaryColor: colors.primary,
              ),
              child: CupertinoPageScaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                navigationBar: CupertinoNavigationBar(
                  middle: const Text('Tài khoản'),
                  backgroundColor: colors.surface.withValues(alpha: .96),
                  border: const Border(
                    bottom: BorderSide(color: Colors.transparent),
                  ),
                  leading: CupertinoNavigationBarBackButton(
                    color: colors.onSurface,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                child: SafeArea(
                  child: _AccountContent(
                    user: user,
                    onCopyAccount: () => _copyAccount(context),
                    onSignOut: onSignOut,
                  ),
                ),
              ),
            )
          : Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              appBar: AppBar(
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
                centerTitle: true,
                title: const Text('Tài khoản'),
                leading: IconButton(
                  tooltip: 'Quay lại',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
              body: SafeArea(
                top: false,
                child: _AccountContent(
                  user: user,
                  onCopyAccount: () => _copyAccount(context),
                  onSignOut: onSignOut,
                ),
              ),
            ),
    );
  }

  Future<void> _copyAccount(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: user.username));
    if (!context.mounted) return;

    if (Theme.of(context).platform == TargetPlatform.iOS) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: const Text('Đã sao chép'),
          content: const Text('Tên tài khoản đã được sao chép.'),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã sao chép tên tài khoản.'),
        ),
      );
  }
}

class _AccountContent extends StatefulWidget {
  const _AccountContent({
    required this.user,
    required this.onCopyAccount,
    required this.onSignOut,
  });

  final AuthUser user;
  final VoidCallback onCopyAccount;
  final Future<void> Function() onSignOut;

  @override
  State<_AccountContent> createState() => _AccountContentState();
}

class _AccountContentState extends State<_AccountContent> {
  late final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final contentWidth = !availableWidth.isFinite || availableWidth > 560
            ? 560.0
            : availableWidth;

        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: contentWidth,
            height: constraints.maxHeight,
            child: ListView(
              key: const PageStorageKey<String>('account-page-scroll'),
              controller: _scrollController,
              primary: false,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                AccountProfileCard(user: widget.user, isDark: isDark),
                const SizedBox(height: 12),
                AccountInfoCard(
                  username: widget.user.username,
                  email: null,
                  phone: null,
                  onCopyAccount: widget.onCopyAccount,
                ),
                const SizedBox(height: 16),
                AccountSection(
                  title: 'Vai trò',
                  icon: Icons.verified_user_outlined,
                  children: [AccountRoleCard(isDark: isDark)],
                ),
                const SizedBox(height: 14),
                AccountSection(
                  title: 'Tài khoản và bảo mật',
                  icon: Icons.lock_outline_rounded,
                  children: const [
                    AccountSettingRow(
                      icon: Icons.key_outlined,
                      label: 'Đổi mật khẩu',
                      status: 'Chưa khả dụng',
                    ),
                    AccountSettingRow(
                      icon: Icons.verified_user_outlined,
                      label: 'Xác thực hai lớp (2FA)',
                      status: 'Chưa cấu hình',
                    ),
                    AccountSettingRow(
                      icon: Icons.devices_other_outlined,
                      label: 'Thiết bị đăng nhập',
                      status: 'Chưa cấu hình',
                      isLast: true,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AccountSection(
                  title: 'Cài đặt',
                  icon: Icons.settings_outlined,
                  children: [
                    const AccountSettingRow(
                      icon: Icons.notifications_none_rounded,
                      label: 'Thông báo',
                      status: 'Chưa cấu hình',
                    ),
                    AccountSettingRow(
                      icon: isDark
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      label: 'Giao diện',
                      value: isDark ? 'Tối' : 'Sáng',
                      onTap: () => context.read<AppThemeCubit>().toggleTheme(),
                    ),
                    const AccountSettingRow(
                      icon: Icons.language_rounded,
                      label: 'Ngôn ngữ',
                      value: 'Tiếng Việt',
                      isLast: true,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _SignOutButton(onPressed: widget.onSignOut),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.onPressed});

  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final error = Theme.of(context).colorScheme.error;
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.logout_rounded, color: error, size: 20),
        const SizedBox(width: 9),
        Text(
          'Đăng xuất',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: error,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: error),
    );

    if (isIOS) {
      return Container(
        height: 50,
        decoration: decoration,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 50),
          onPressed: () async => onPressed(),
          child: content,
        ),
      );
    }

    return SizedBox(
      height: 50,
      child: OutlinedButton(
        onPressed: () async => onPressed(),
        style: OutlinedButton.styleFrom(
          foregroundColor: error,
          side: BorderSide(color: error),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: content,
      ),
    );
  }
}
