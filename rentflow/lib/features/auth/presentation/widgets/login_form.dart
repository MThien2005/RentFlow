import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import 'auth_text_field.dart';
import 'social_login_button.dart';

enum AuthIntent { google, phone }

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
  final void Function(String username, String password) onSignIn;
  final bool isSubmitting;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _signInFormKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _identityController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_signInFormKey.currentState?.validate() ?? false)) return;
    widget.onSignIn(_identityController.text.trim(), _passwordController.text);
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
        _AuthTabs(isDark: isDark),
        const SizedBox(height: 10),
        Text(
          'Quản lý nhà trọ của bạn dễ dàng hơn.',
          style: RentFlowTypography.body(context).copyWith(
            color: secondaryText,
            height: 1.35,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        if (kDebugMode) ...[
          _DemoCredentials(
            isDark: isDark,
            onTap: () {
              _identityController.text = 'admin123';
              _passwordController.text = 'admin123';
            },
          ),
          const SizedBox(height: 8),
        ],
        AutofillGroup(
          child: Form(
            key: _signInFormKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  controller: _identityController,
                  label: 'Email hoặc tài khoản',
                  hint: 'Nhập email, số điện thoại hoặc tài khoản',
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
                  hint: 'Nhập mật khẩu',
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

class _DemoCredentials extends StatelessWidget {
  const _DemoCredentials({required this.isDark, required this.onTap});

  final bool isDark;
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
      label: 'Điền tài khoản demo: admin123 / admin123',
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
                        'Dùng tài khoản demo',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: titleColor,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        'admin123 / admin123',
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
    final active = isDark
        ? RentFlowPalette.darkText
        : RentFlowPalette.lightText;
    final inactive = isDark
        ? RentFlowPalette.darkMuted
        : RentFlowPalette.lightMuted;
    final divider = isDark
        ? RentFlowPalette.darkBorder
        : RentFlowPalette.lightBorder;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final tabHeight = (36 * textScale + 24).clamp(60.0, 140.0).toDouble();

    return SizedBox(
      height: tabHeight,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(height: 1, color: divider),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: FractionallySizedBox(
              widthFactor: .5,
              child: Container(
                height: 2.5,
                decoration: BoxDecoration(
                  color: RentFlowPalette.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Row(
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
          child: SizedBox(
            height: height,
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
            colors: [Color(0xFF1F6FF0), Color(0xFF145BD1)],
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
