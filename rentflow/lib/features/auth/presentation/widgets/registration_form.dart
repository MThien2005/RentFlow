import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/auth_user.dart';
import 'auth_primary_button.dart';
import 'auth_text_field.dart';

class RegistrationForm extends StatefulWidget {
  const RegistrationForm({
    required this.isDark,
    required this.onBackToSignIn,
    required this.onUnavailable,
    this.onRegister,
    this.role = UserRole.owner,
    this.isSubmitting = false,
    super.key,
  });

  final bool isDark;
  final VoidCallback onBackToSignIn;
  final VoidCallback onUnavailable;
  final void Function(String, String, String, String, UserRole)? onRegister;
  final UserRole role;
  final bool isSubmitting;

  @override
  State<RegistrationForm> createState() => _RegistrationFormState();
}

class _RegistrationFormState extends State<RegistrationForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _identityController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  @override
  void dispose() {
    _nameController.dispose();
    _identityController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSubmitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_formKey.currentState?.validate() ?? false) {
      final register = widget.onRegister;
      if (register == null) {
        widget.onUnavailable();
      } else {
        register(
          _nameController.text.trim(),
          _identityController.text.trim(),
          widget.role == UserRole.tenant ? _phoneController.text.trim() : '',
          _passwordController.text,
          widget.role,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tạo tài khoản mới',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Điền thông tin để bắt đầu sử dụng RentFlow.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        AutofillGroup(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              children: [
                AuthTextField(
                  controller: _nameController,
                  label: 'Họ và tên',
                  hint: 'Họ và tên',
                  icon: Icons.person_outline_rounded,
                  iosIcon: CupertinoIcons.person,
                  isDark: widget.isDark,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  validator: (value) => (value?.trim().isNotEmpty ?? false)
                      ? null
                      : 'Vui lòng nhập họ và tên.',
                ),
                const SizedBox(height: 10),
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
                  isDark: widget.isDark,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.email,
                    AutofillHints.telephoneNumber,
                  ],
                  validator: widget.onRegister == null
                      ? _validateIdentity
                      : (value) =>
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(value?.trim() ?? '')
                            ? null
                            : 'Email chưa đúng định dạng.',
                ),
                if (widget.onRegister != null &&
                    widget.role == UserRole.tenant) ...[
                  const SizedBox(height: 10),
                  AuthTextField(
                    controller: _phoneController,
                    label: 'Số điện thoại',
                    hint: 'Số điện thoại',
                    icon: Icons.phone_outlined,
                    iosIcon: CupertinoIcons.phone,
                    isDark: widget.isDark,
                    keyboardType: TextInputType.phone,
                    validator: (value) {
                      final phone = value?.trim() ?? '';
                      final digits = phone.replaceAll(RegExp(r'\D'), '');
                      return RegExp(r'^\+?[0-9 ()-]+$').hasMatch(phone) &&
                              phone.length <= 30 &&
                              digits.length >= 7 &&
                              digits.length <= 15
                          ? null
                          : 'Số điện thoại chưa đúng định dạng.';
                    },
                  ),
                ],
                const SizedBox(height: 10),
                AuthTextField(
                  controller: _passwordController,
                  label: 'Mật khẩu',
                  hint: 'Tạo mật khẩu',
                  icon: Icons.lock_outline_rounded,
                  iosIcon: CupertinoIcons.lock,
                  isDark: widget.isDark,
                  obscureText: _obscurePassword,
                  onToggleVisibility: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (value) {
                    if ((value?.length ?? 0) < 6) {
                      return 'Mật khẩu cần có ít nhất 6 ký tự.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                AuthTextField(
                  controller: _confirmPasswordController,
                  label: 'Xác nhận mật khẩu',
                  hint: 'Nhập lại mật khẩu',
                  icon: Icons.lock_outline_rounded,
                  iosIcon: CupertinoIcons.lock,
                  isDark: widget.isDark,
                  textInputAction: TextInputAction.done,
                  obscureText: _obscureConfirmation,
                  onToggleVisibility: () {
                    setState(() {
                      _obscureConfirmation = !_obscureConfirmation;
                    });
                  },
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (value) =>
                      value == _passwordController.text &&
                          (value?.isNotEmpty ?? false)
                      ? null
                      : 'Mật khẩu xác nhận chưa khớp.',
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: widget.isDark
                ? RentFlowPalette.darkInput
                : RentFlowPalette.lightInput,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.isDark
                  ? RentFlowPalette.darkBorder
                  : RentFlowPalette.lightBorder,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 19,
                  color: colors.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.onRegister == null
                        ? 'Đăng ký chưa được kết nối. Thông tin chưa được lưu.'
                        : 'Bạn cần xác minh email để hoàn tất đăng ký.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AuthPrimaryButton(
          label: 'Tạo tài khoản',
          isLoading: widget.isSubmitting,
          onPressed: _submit,
        ),
        const SizedBox(height: 12),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Đã có tài khoản? ',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              TextButton(
                onPressed: widget.onBackToSignIn,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 2,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: RentFlowPalette.accentBright,
                ),
                child: const Text(
                  'Đăng nhập',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? _validateIdentity(String? value) {
    final identity = value?.trim() ?? '';
    if (identity.isEmpty) return 'Vui lòng nhập email hoặc số điện thoại.';
    if (identity.contains('@')) {
      return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(identity)
          ? null
          : 'Email chưa đúng định dạng.';
    }
    return RegExp(r'^\+?[0-9 ()-]{7,}$').hasMatch(identity)
        ? null
        : 'Số điện thoại chưa đúng định dạng.';
  }
}
