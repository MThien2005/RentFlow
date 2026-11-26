import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/auth_user.dart';
import 'auth_text_field.dart';
import 'social_login_button.dart';

enum AuthIntent { google, phone }

enum _LoginRole { tenant, ownerManager }

/// The sign-in form, kept separate from the page layout.
class LoginForm extends StatefulWidget {
  const LoginForm({
    required this.isDark,
    required this.onAuthIntent,
    required this.onSignIn,
    this.isSubmitting = false,
    super.key,
  });

  final bool isDark;
  final ValueChanged<AuthIntent> onAuthIntent;
  final void Function(String username, String password, UserRole role) onSignIn;
  final bool isSubmitting;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _signInFormKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  _LoginRole _selectedRole = _LoginRole.tenant;

  @override
  void dispose() {
    _identityController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_signInFormKey.currentState?.validate() ?? false)) return;
    widget.onSignIn(
      _identityController.text.trim(),
      _passwordController.text,
      _selectedRole == _LoginRole.tenant ? UserRole.tenant : UserRole.owner,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final secondaryText = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;
    final divider = isDark
        ? RentFlowPalette.darkBorder
        : RentFlowPalette.lightBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoleSelector(
          isDark: isDark,
          selectedRole: _selectedRole,
          onChanged: (role) => setState(() => _selectedRole = role),
        ),
        const SizedBox(height: 10),
        _AuthTabs(isDark: isDark),
        const SizedBox(height: 10),
        AutofillGroup(
          child: Form(
            key: _signInFormKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  controller: _identityController,
                  label: 'Email hoặc số điện thoại',
                  hint: 'Email hoặc số điện thoại',
                  icon: Icons.mail_outline_rounded,
                  iosIcon: CupertinoIcons.envelope,
                  isDark: isDark,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
                  validator: _validateIdentity,
                  onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                ),
                const SizedBox(height: 10),
                AuthTextField(
                  controller: _passwordController,
                  label: 'Mật khẩu',
                  hint: 'Mật khẩu',
                  icon: Icons.lock_outline_rounded,
                  iosIcon: CupertinoIcons.lock,
                  isDark: isDark,
                  textInputAction: TextInputAction.done,
                  obscureText: _obscurePassword,
                  onToggleVisibility: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                  autofillHints: const [AutofillHints.password],
                  validator: (value) => value?.isNotEmpty ?? false
                      ? null
                      : 'Vui lòng nhập mật khẩu.',
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        _UnavailableRecovery(isDark: isDark),
        const SizedBox(height: 6),
        _PrimaryAuthButton(
          label: 'Đăng nhập',
          isLoading: widget.isSubmitting,
          onPressed: _submit,
        ),
        if (kDebugMode) ...[
          const SizedBox(height: 10),
          _DemoCredentials(
            isDark: isDark,
            username: _selectedRole == _LoginRole.tenant
                ? 'tenant123'
                : 'admin123',
            onTap: () {
              final username = _selectedRole == _LoginRole.tenant
                  ? 'tenant123'
                  : 'admin123';
              _identityController.text = username;
              _passwordController.text = username;
            },
          ),
          if (_selectedRole == _LoginRole.ownerManager) ...[
            const SizedBox(height: 8),
            _DemoCredentials(
              isDark: isDark,
              title: 'Dùng tài khoản quản lý viên',
              username: 'manager123',
              onTap: () {
                _identityController.text = 'manager123';
                _passwordController.text = 'manager123';
              },
            ),
          ],
        ],
        const SizedBox(height: 8),
        _OrDivider(
          label: 'Hoặc đăng nhập với',
          color: secondaryText,
          divider: divider,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final googleOption = SocialLoginButton(
              label: 'Google',
              statusLabel: 'Chưa cấu hình',
              google: true,
              isDark: isDark,
              isAvailable: false,
              onPressed: () => widget.onAuthIntent(AuthIntent.google),
            );
            final phoneOption = SocialLoginButton(
              label: 'Số điện thoại',
              statusLabel: 'Chưa cấu hình',
              isDark: isDark,
              isAvailable: false,
              onPressed: () => widget.onAuthIntent(AuthIntent.phone),
            );

            if (constraints.maxWidth < 320 || textScale > 1.25) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  googleOption,
                  const SizedBox(height: 8),
                  phoneOption,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: googleOption),
                const SizedBox(width: 10),
                Expanded(child: phoneOption),
              ],
            );
          },
        ),
      ],
    );
  }

  String? _validateIdentity(String? value) {
    final identity = value?.trim() ?? '';
    if (identity.isEmpty) {
      return 'Vui lòng nhập email, số điện thoại hoặc tài khoản.';
    }
    if (RegExp(r'^[A-Za-z][A-Za-z0-9_.-]{2,}$').hasMatch(identity)) {
      return null;
    }
    if (identity.contains('@')) {
      final emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
      return emailPattern.hasMatch(identity)
          ? null
          : 'Email chưa đúng định dạng.';
    }
    final phonePattern = RegExp(r'^\+?[0-9 ()-]{7,}$');
    return phonePattern.hasMatch(identity)
        ? null
        : 'Hãy nhập email hoặc số điện thoại hợp lệ.';
  }
}

class _RoleSelector extends StatelessWidget {
  const _RoleSelector({
    required this.isDark,
    required this.selectedRole,
    required this.onChanged,
  });

  final bool isDark;
  final _LoginRole selectedRole;
  final ValueChanged<_LoginRole> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? RentFlowPalette.darkInput : RentFlowPalette.lightInput,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark
              ? RentFlowPalette.darkBorder
              : RentFlowPalette.lightBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _option(
            context,
            role: _LoginRole.tenant,
            title: 'Người thuê',
            subtitle: '(Tenant)',
            icon: Icons.person_outline_rounded,
          ),
          _option(
            context,
            role: _LoginRole.ownerManager,
            title: 'Chủ nhà / Quản lý',
            subtitle: '(Owner / Manager)',
            icon: Icons.apartment_rounded,
          ),
        ],
      ),
    );
  }

  Widget _option(
    BuildContext context, {
    required _LoginRole role,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = selectedRole == role;
    final color = selected
        ? Colors.white
        : isDark
        ? RentFlowPalette.darkText
        : RentFlowPalette.lightText;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: '$title $subtitle',
        child: ExcludeSemantics(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              onTap: () => onChanged(role),
              borderRadius: BorderRadius.circular(22),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? RentFlowPalette.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: selected
                        ? RentFlowPalette.accentBright
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 22, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: RentFlowTypography.supporting(context)
                                .copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: RentFlowTypography.supporting(
                              context,
                            ).copyWith(color: color),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoCredentials extends StatelessWidget {
  const _DemoCredentials({
    required this.isDark,
    required this.username,
    required this.onTap,
    this.title = 'Dùng tài khoản demo',
  });

  final bool isDark;
  final String title;
  final String username;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark
        ? RentFlowPalette.darkText
        : RentFlowPalette.lightText;
    final detailColor = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;

    return Semantics(
      button: true,
      label: '$title: $username / $username',
      child: Material(
        color: isDark ? RentFlowPalette.darkInput : RentFlowPalette.lightInput,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? RentFlowPalette.darkBorder
                    : RentFlowPalette.lightBorder,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.key_rounded,
                  color: RentFlowPalette.accentBright,
                  size: 20,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: titleColor,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        '$username / $username',
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: detailColor),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: RentFlowPalette.accentBright,
                  size: 19,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthTabs extends StatelessWidget {
  const _AuthTabs({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    const active = Colors.white;
    final inactive = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final tabHeight = (36 * textScale + 14).clamp(54.0, 140.0).toDouble();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? RentFlowPalette.darkInput : RentFlowPalette.lightInput,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark
              ? RentFlowPalette.darkBorder
              : RentFlowPalette.lightBorder,
        ),
      ),
      child: Row(
        children: [
          _AuthTab(
            label: 'Đăng nhập',
            selected: true,
            textColor: active,
            height: tabHeight,
          ),
          _AuthTab(
            label: 'Đăng ký',
            status: 'Chưa khả dụng',
            selected: false,
            textColor: inactive,
            height: tabHeight,
          ),
        ],
      ),
    );
  }
}

class _AuthTab extends StatelessWidget {
  const _AuthTab({
    required this.label,
    required this.selected,
    required this.textColor,
    required this.height,
    this.status,
  });

  final String label;
  final bool selected;
  final Color textColor;
  final double height;
  final String? status;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        container: true,
        label: status == null ? label : '$label. $status',
        selected: selected,
        enabled: false,
        child: ExcludeSemantics(
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: selected ? RentFlowPalette.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(25),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: RentFlowTypography.control(context).copyWith(
                    color: textColor,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    status!,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: RentFlowTypography.supporting(
                      context,
                    ).copyWith(color: textColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnavailableRecovery extends StatelessWidget {
  const _UnavailableRecovery({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final foreground = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;

    return Semantics(
      label: 'Quên mật khẩu. Chưa khả dụng',
      enabled: false,
      child: SizedBox(
        width: double.infinity,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Quên mật khẩu?  ',
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(
                text: 'Chưa khả dụng',
                style: TextStyle(color: foreground),
              ),
            ],
          ),
          textAlign: TextAlign.right,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: RentFlowTypography.supporting(context).copyWith(height: 1.2),
        ),
      ),
    );
  }
}

class _PrimaryAuthButton extends StatelessWidget {
  const _PrimaryAuthButton({
    required this.label,
    required this.onPressed,
    required this.isLoading,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final child = isLoading
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Đang đăng nhập',
                style: RentFlowTypography.control(
                  context,
                ).copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: RentFlowTypography.control(
                  context,
                ).copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 10),
              Icon(
                isIOS
                    ? CupertinoIcons.arrow_right
                    : Icons.arrow_forward_rounded,
                size: 19,
                color: Colors.white,
              ),
            ],
          );

    return SizedBox(
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF00A8E8), Color(0xFF145BD1)],
          ),
          borderRadius: BorderRadius.circular(15),
        ),
        child: isIOS
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 54),
                borderRadius: BorderRadius.circular(15),
                onPressed: isLoading ? null : onPressed,
                child: child,
              )
            : Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: isLoading ? null : onPressed,
                  borderRadius: BorderRadius.circular(15),
                  child: Center(child: child),
                ),
              ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider({
    required this.label,
    required this.color,
    required this.divider,
  });

  final String label;
  final Color color;
  final Color divider;

  @override
  Widget build(BuildContext context) {
    final style = RentFlowTypography.supporting(context).copyWith(color: color);
    if (MediaQuery.textScalerOf(context).scale(1) > 1.25) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(label, textAlign: TextAlign.center, style: style),
        ),
      );
    }

    return Row(
      children: [
        Expanded(child: Divider(color: divider, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(label, style: style),
        ),
        Expanded(child: Divider(color: divider, height: 1)),
      ],
    );
  }
}
