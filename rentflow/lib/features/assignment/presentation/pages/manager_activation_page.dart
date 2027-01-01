import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../bloc/manager_activation_cubit.dart';

class ManagerActivationPage extends StatefulWidget {
  const ManagerActivationPage({super.key});

  @override
  State<ManagerActivationPage> createState() => _ManagerActivationPageState();
}

class _ManagerActivationPageState extends State<ManagerActivationPage> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _code.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocConsumer<ManagerActivationCubit, ManagerActivationState>(
      listener: (context, state) {
        if (state.activated) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Kích hoạt thành công. Đăng nhập Manager để tiếp tục.',
              ),
            ),
          );
        }
      },
      builder: (context, state) => Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          title: const Text('Kích hoạt tài khoản nhân viên'),
          backgroundColor: palette.background,
          foregroundColor: palette.text,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    RoomPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Nhập mã lời mời',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: palette.text,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Mã chỉ dùng một lần, gắn với email Owner đã mời và hết hạn sau 7 ngày.',
                            style: TextStyle(color: palette.secondary),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _code,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                              labelText: 'Mã kích hoạt',
                              prefixIcon: Icon(Icons.key_rounded),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Nhập mã lời mời.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              labelText: 'Email được mời',
                              prefixIcon: Icon(Icons.mail_outline_rounded),
                            ),
                            validator: (value) =>
                                value == null ||
                                    !RegExp(
                                      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                    ).hasMatch(value.trim())
                                ? 'Nhập email hợp lệ.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: 'Mật khẩu đăng nhập',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (value) =>
                                value == null || value.length < 8
                                ? 'Mật khẩu cần ít nhất 8 ký tự.'
                                : null,
                          ),
                          if (state.error != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              state.error!,
                              style: TextStyle(color: palette.red),
                            ),
                          ],
                          if (state.message != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              state.message!,
                              style: TextStyle(color: palette.cyan),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: state.busy
                                ? null
                                : () {
                                    if (!_formKey.currentState!.validate()) {
                                      return;
                                    }
                                    context
                                        .read<ManagerActivationCubit>()
                                        .begin(
                                          email: _email.text,
                                          password: _password.text,
                                        );
                                  },
                            icon: const Icon(Icons.mark_email_read_outlined),
                            label: Text(
                              state.busy
                                  ? 'Đang xử lý...'
                                  : 'Tạo tài khoản / gửi email xác minh',
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: state.busy
                                ? null
                                : () {
                                    if (!_formKey.currentState!.validate()) {
                                      return;
                                    }
                                    context
                                        .read<ManagerActivationCubit>()
                                        .complete(_code.text);
                                  },
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text(
                              'Tôi đã xác minh email — kích hoạt',
                            ),
                          ),
                          if (state.busy) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            'Mã, email xác minh và quyền được kiểm tra lại bằng Firestore Security Rules. Mật khẩu không được lưu trong Firestore.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.secondary),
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
