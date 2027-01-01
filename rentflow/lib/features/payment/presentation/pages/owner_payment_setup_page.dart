import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/payos_payment.dart';
import '../bloc/payos_payment_cubit.dart';

class OwnerPaymentSetupPage extends StatefulWidget {
  const OwnerPaymentSetupPage({super.key});

  @override
  State<OwnerPaymentSetupPage> createState() => _OwnerPaymentSetupPageState();
}

class _OwnerPaymentSetupPageState extends State<OwnerPaymentSetupPage> {
  final _clientId = TextEditingController();
  final _apiKey = TextEditingController();
  final _checksumKey = TextEditingController();
  PayosOwnerChannel? _channel;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    context.read<PayosPaymentCubit>().loadOwnerChannel();
  }

  @override
  void dispose() {
    _clientId.dispose();
    _apiKey.dispose();
    _checksumKey.dispose();
    super.dispose();
  }

  void _onState(PayosPaymentState state) {
    if (state is PayosPaymentBusy) {
      setState(() {
        _busy = true;
        _error = null;
      });
    } else if (state is PayosOwnerChannelLoaded) {
      setState(() {
        _busy = false;
        _channel = state.channel;
        _error = null;
      });
      _clientId.clear();
      _apiKey.clear();
      _checksumKey.clear();
    } else if (state is PayosPaymentFailure) {
      setState(() {
        _busy = false;
        _error = state.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final channel = _channel;
    return BlocListener<PayosPaymentCubit, PayosPaymentState>(
      listener: (_, state) => _onState(state),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: const Text('Thiết lập thanh toán online'),
          backgroundColor: colors.surface,
          foregroundColor: colors.onSurface,
        ),
        body: Stack(
          children: [
            ListView(
              key: const ValueKey('owner-payment-setup-list'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                _PaymentCard(
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.account_balance_wallet_outlined,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              channel?.connected == true
                                  ? 'Đã kết nối payOS'
                                  : 'Chưa kết nối',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              channel?.connected == true
                                  ? 'Tài khoản nhận tiền đã được xác minh từ payOS.'
                                  : 'Kết nối tài khoản payOS riêng của bạn.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        channel?.connected == true
                            ? Icons.link_rounded
                            : Icons.link_off_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _PaymentCard(
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bật thanh toán online'),
                    subtitle: Text(
                      channel?.connected == true
                          ? 'Tenant có thể thanh toán hóa đơn đủ điều kiện.'
                          : 'Kết nối payOS trước khi bật.',
                    ),
                    value: channel?.enabled == true,
                    onChanged: _busy || channel?.connected != true
                        ? null
                        : (value) => context
                              .read<PayosPaymentCubit>()
                              .setEnabled(value),
                  ),
                ),
                const SizedBox(height: 14),
                _PaymentCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tài khoản nhận tiền',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ReadOnlyField(
                        label: 'Tên chủ tài khoản',
                        value: channel?.accountName ?? 'Chưa xác minh',
                      ),
                      const SizedBox(height: 10),
                      _ReadOnlyField(
                        label: 'Số tài khoản',
                        value: channel?.accountNumber ?? 'Chưa xác minh',
                      ),
                      const SizedBox(height: 10),
                      _ReadOnlyField(
                        label: 'Ngân hàng',
                        value: channel?.bankName ?? 'Chưa xác minh',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _PaymentCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Kết nối payOS',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _StatusChip(
                            label: channel?.connected == true
                                ? 'Đã xác minh'
                                : 'Chưa kết nối',
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Thông tin xác thực chỉ được gửi đến Backend qua HTTPS và được mã hóa phía máy chủ. Không lưu khóa trong ứng dụng.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _SecretField(
                        controller: _clientId,
                        label: 'Client ID',
                        obscure: false,
                      ),
                      const SizedBox(height: 10),
                      _SecretField(controller: _apiKey, label: 'API Key'),
                      const SizedBox(height: 10),
                      _SecretField(
                        controller: _checksumKey,
                        label: 'Checksum Key',
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _connect,
                          icon: const Icon(Icons.link_rounded),
                          label: Text(
                            channel?.connected == true
                                ? 'Cập nhật kết nối'
                                : 'Kết nối payOS',
                          ),
                        ),
                      ),
                      if (channel?.connected == true) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _confirmDisconnect(context),
                            icon: const Icon(Icons.link_off_rounded),
                            label: const Text('Ngắt kết nối payOS'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
            if (_busy)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x33000000),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _connect() async {
    if (_clientId.text.trim().isEmpty ||
        _apiKey.text.trim().isEmpty ||
        _checksumKey.text.trim().isEmpty) {
      setState(
        () => _error = 'Vui lòng nhập đủ Client ID, API Key và Checksum Key.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xác nhận cập nhật webhook payOS'),
        content: const Text(
          'PayOS sẽ kiểm tra và thêm hoặc cập nhật URL webhook của toàn bộ '
          'kênh thanh toán này. Nếu kênh đang được dùng ở ứng dụng khác, '
          'webhook hiện tại có thể bị thay thế. Chỉ tiếp tục nếu đây là kênh '
          'riêng cho RentFlow hoặc bạn đã chấp thuận chuyển webhook.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đã xác nhận, tiếp tục'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      _clientId.clear();
      _apiKey.clear();
      _checksumKey.clear();
      setState(() {});
      return;
    }
    final clientId = _clientId.text;
    final apiKey = _apiKey.text;
    final checksumKey = _checksumKey.text;
    _clientId.clear();
    _apiKey.clear();
    _checksumKey.clear();
    context.read<PayosPaymentCubit>().connect(
      clientId: clientId,
      apiKey: apiKey,
      checksumKey: checksumKey,
    );
  }

  Future<void> _confirmDisconnect(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ngắt kết nối payOS?'),
        content: const Text(
          'Các checkout đang hoạt động sẽ được giữ để đối soát; không thể tạo yêu cầu thanh toán mới.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ngắt kết nối'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      this.context.read<PayosPaymentCubit>().disconnect();
    }
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: child,
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: Text(value),
  );
}

class _SecretField extends StatelessWidget {
  const _SecretField({
    required this.controller,
    required this.label,
    this.obscure = true,
  });
  final TextEditingController controller;
  final String label;
  final bool obscure;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: obscure,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
