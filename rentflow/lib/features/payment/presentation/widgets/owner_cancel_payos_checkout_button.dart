import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/payos_payment_cubit.dart';

class OwnerCancelPayosCheckoutButton extends StatelessWidget {
  const OwnerCancelPayosCheckoutButton({
    required this.invoiceId,
    this.onStatusRefreshed,
    super.key,
  });
  final String invoiceId;
  final VoidCallback? onStatusRefreshed;

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<PayosPaymentCubit, PayosPaymentState>(
    listener: (context, state) {
      if (state is PayosPaymentFailure) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(state.message)));
      } else if (state is PayosStatusLoaded) {
        final message = switch (state.status.status) {
          'CANCELLED' =>
            'Yêu cầu thanh toán online đã hủy. Có thể ghi nhận tiền mặt.',
          'NO_ACTIVE_ORDER' =>
            'Hóa đơn hiện không có yêu cầu thanh toán online đang hoạt động.',
          'PAID' => 'payOS đã nhận tiền; hóa đơn được đồng bộ từ Backend.',
          _ =>
            'payOS chưa xác nhận hủy. Hóa đơn vẫn được khóa để tránh ghi nhận trùng.',
        };
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
        onStatusRefreshed?.call();
      }
    },
    builder: (context, state) => SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: state is PayosPaymentBusy ? null : () => _confirm(context),
        icon: state is PayosPaymentBusy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.cancel_outlined),
        label: Text(
          state is PayosPaymentBusy
              ? 'Đang đối soát link…'
              : 'Hủy link thanh toán online',
        ),
      ),
    ),
  );

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hủy link thanh toán online?'),
        content: const Text(
          'Backend sẽ xác minh trạng thái với payOS trước khi cho phép ghi nhận tiền mặt. Nếu payOS đã nhận tiền, giao dịch sẽ được đồng bộ thay vì hủy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đối soát và hủy'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    context.read<PayosPaymentCubit>().cancelCheckout(invoiceId);
  }
}
