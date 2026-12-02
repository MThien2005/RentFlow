import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/auth_user.dart';
import '../bloc/auth_cubit.dart';
import '../bloc/auth_state.dart';

class TenantLinkPending extends StatelessWidget {
  const TenantLinkPending({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Chờ liên kết hợp đồng',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Tài khoản đã được tạo. Vui lòng liên hệ chủ nhà để được xác minh và liên kết hợp đồng.',
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: context.read<AuthCubit>().signOut,
          child: const Text('Đăng xuất'),
        ),
      ],
    );
  }
}

class RegistrationPendingForm extends StatefulWidget {
  const RegistrationPendingForm({required this.state, super.key});

  final AuthRegistrationPending state;

  @override
  State<RegistrationPendingForm> createState() =>
      _RegistrationPendingFormState();
}

class _RegistrationPendingFormState extends State<RegistrationPendingForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.state.draft?.fullName);
  late final _phone = TextEditingController(
    text: widget.state.draft?.phoneNumber,
  );
  late UserRole _role = widget.state.draft?.role ?? UserRole.owner;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AuthCubit>();
    if (widget.state.automatic) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.state.needsVerification
                ? 'Xác minh email'
                : 'Chưa thể hoàn tất đăng ký',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            widget.state.message ??
                'Mở email xác minh. Ứng dụng sẽ tự hoàn tất đăng ký khi bạn quay lại.',
          ),
          const SizedBox(height: 16),
          if (widget.state.canRetry)
            FilledButton(
              onPressed: cubit.retryRegistration,
              child: const Text('Thử lại'),
            ),
          if (widget.state.needsVerification)
            TextButton(
              onPressed: cubit.resendVerification,
              child: const Text('Gửi lại email xác minh'),
            ),
          TextButton(onPressed: cubit.signOut, child: const Text('Đăng xuất')),
        ],
      );
    }
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.state.needsVerification
                ? 'Xác minh email'
                : 'Hoàn tất đăng ký',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            widget.state.message ??
                'Mở email xác minh, sau đó quay lại để hoàn tất đăng ký.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<UserRole>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Loại tài khoản'),
            items: const [
              DropdownMenuItem(value: UserRole.owner, child: Text('Chủ nhà')),
              DropdownMenuItem(
                value: UserRole.tenant,
                child: Text('Người thuê'),
              ),
            ],
            onChanged: (role) {
              if (role != null) setState(() => _role = role);
            },
          ),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Họ và tên'),
            validator: (value) => value?.trim().isNotEmpty == true
                ? null
                : 'Vui lòng nhập họ và tên.',
          ),
          if (_role == UserRole.tenant)
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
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
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (_form.currentState?.validate() != true) return;
              cubit.completeRegistration(
                RegistrationDraft(
                  role: _role,
                  fullName: _name.text.trim(),
                  phoneNumber: _phone.text.trim(),
                ),
              );
            },
            child: const Text('Kiểm tra và hoàn tất'),
          ),
          if (widget.state.needsVerification)
            TextButton(
              onPressed: cubit.resendVerification,
              child: const Text('Gửi lại email xác minh'),
            ),
          TextButton(onPressed: cubit.signOut, child: const Text('Đăng xuất')),
        ],
      ),
    );
  }
}
