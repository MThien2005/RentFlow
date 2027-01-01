import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/auth_user.dart';
import 'auth_primary_button.dart';
import 'auth_text_field.dart';
import 'registration_form.dart';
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
    this.onRegister,
    this.onResetPassword,
    super.key,
  });

  final bool isDark;
  final ValueChanged<AuthIntent> onAuthIntent;
  final void Function(String username, String password, UserRole role) onSignIn;
  final bool isSubmitting;
  final void Function(String, String, String, String, UserRole)? onRegister;
  final Future<String> Function(String)? onResetPassword;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _signInFormKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  _LoginRole _selectedRole = _LoginRole.tenant;
  bool _showRegistration = false;

  @override
  void dispose() {
    _identityController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSubmitting) return;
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
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _showRegistration
              ? RegistrationForm(
                  key: const ValueKey('registration-form'),
                  isDark: isDark,
                  onBackToSignIn: () => setState(() {
                    _showRegistration = false;
                  }),
                  onUnavailable: _showRegistrationUnavailable,
                  onRegister: widget.onRegister,
                  role: _selectedRole == _LoginRole.tenant
                      ? UserRole.tenant
                      : UserRole.owner,
                  isSubmitting: widget.isSubmitting,
                )
              : _signInContent(
                  key: const ValueKey('sign-in-form'),
                  context: context,
                  isDark: isDark,
                  secondaryText: secondaryText,
                  divider: divider,
                ),
        ),
      ],
    );
  }

  Widget _signInContent({
    required Key key,
    required BuildContext context,
    required bool isDark,
    required Color secondaryText,
    required Color divider,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AutofillGroup(
          child: Form(
            key: _signInFormKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  controller: _identityController,
                  label: widget.onRegister == null
                      ? 'Email hoặc số điện thoại'
                      : 'Email',
                  hint: widget.onRegister == null
                      ? 'Email hoặc số điện thoại'
                      : 'Email',
                  icon: Icons.mail_outline_rounded,
                  iosIcon: CupertinoIcons.envelope,
                  isDark: isDark,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
                  validator: widget.onRegister == null
                      ? _validateIdentity
                      : (value) =>
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(value?.trim() ?? '')
                            ? null
                            : 'Email chưa đúng định dạng.',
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
        if (widget.onResetPassword == null)
          _UnavailableRecovery(isDark: isDark)
        else
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                final email = _identityController.text.trim();
                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Vui lòng nhập email hợp lệ.'),
                    ),
                  );
                  return;
                }
                final message = await widget.onResetPassword!(email);
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
              },
              child: const Text('Quên mật khẩu?'),
            ),
          ),
        const SizedBox(height: 6),
        AuthPrimaryButton(
          label: 'Đăng nhập',
          isLoading: widget.isSubmitting,
          onPressed: _submit,
        ),
        if (kDebugMode && widget.onRegister == null) ...[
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
        const SizedBox(height: 18),
        _RegistrationPrompt(
          isDark: isDark,
          onTap: () => setState(() => _showRegistration = true),
        ),
      ],
    );
  }

  void _showRegistrationUnavailable() {
    FocusManager.instance.primaryFocus?.unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: const Text(
            'Đăng ký chưa được kết nối. Thông tin chưa được lưu.',
          ),
          backgroundColor: widget.isDark
              ? const Color(0xFF17263A)
              : const Color(0xFF20334A),
        ),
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

class _RegistrationPrompt extends StatelessWidget {
  const _RegistrationPrompt({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Chưa có tài khoản? ',
            style: RentFlowTypography.body(context).copyWith(color: muted),
          ),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: RentFlowPalette.accentBright,
            ),
            child: const Text(
              'Đăng ký ngay',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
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
