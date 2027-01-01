import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../domain/tenant_link_repository.dart';

class TenantLinkPage extends StatefulWidget {
  const TenantLinkPage({super.key});
  @override
  State<TenantLinkPage> createState() => _TenantLinkPageState();
}

class _TenantLinkPageState extends State<TenantLinkPage> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final approved = await context
          .read<TenantLinkRepository>()
          .submitInvitation(_code.text);
      if (!mounted) return;
      setState(
        () => _message = approved
            ? 'Tài khoản đã liên kết. Mở mục Hợp đồng để xem hợp đồng.'
            : 'Đã gửi yêu cầu. Owner sẽ xác nhận trước khi bạn xem được hợp đồng.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _message = error.toString().replaceFirst('Bad state: ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = switch (context.read<AuthCubit>().state) {
      AuthAuthenticated(:final user) => user,
      AuthTenantPending(:final user) => user,
      _ => null,
    };
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Liên kết hồ sơ thuê')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            shrinkWrap: true,
            children: [
              const Icon(Icons.link_rounded, size: 54),
              const SizedBox(height: 16),
              Text(
                'Liên kết hợp đồng thuê',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Nhập mã mời do Owner gửi. Mỗi mã liên kết một hồ sơ thuê; bạn có thể liên kết nhiều hợp đồng của cùng Owner hoặc Owner khác. Bạn chỉ xem được hồ sơ sau khi Owner xác nhận.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _code,
                onChanged: (_) => setState(() {}),
                autocorrect: false,
                textCapitalization: TextCapitalization.none,
                decoration: const InputDecoration(
                  labelText: 'Mã liên kết',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy || _code.text.trim().isEmpty ? null : _submit,
                child: _busy
                    ? const CircularProgressIndicator()
                    : const Text('Gửi yêu cầu liên kết'),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 18),
              Text(
                'Tài khoản: ${user?.displayName ?? 'Tenant'}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
