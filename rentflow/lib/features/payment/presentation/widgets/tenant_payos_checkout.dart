import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../tenant/bill/domain/entities/tenant_bill_invoice.dart';
import '../../domain/entities/payos_payment.dart';
import '../bloc/payos_payment_cubit.dart';

class TenantPayosCheckoutButton extends StatefulWidget {
  const TenantPayosCheckoutButton({
    required this.invoice,
    this.onStatusRefreshed,
    super.key,
  });

  final TenantBillInvoice invoice;
  final VoidCallback? onStatusRefreshed;

  @override
  State<TenantPayosCheckoutButton> createState() =>
      _TenantPayosCheckoutButtonState();
}

class _TenantPayosCheckoutButtonState extends State<TenantPayosCheckoutButton>
    with WidgetsBindingObserver {
  TenantBillInvoice? _latestInvoice;
  PayosCheckout? _checkout;
  bool _qrDialogOpen = false;
  bool _statusRequestInFlight = false;
  bool _presentingSuccess = false;
  int? _completedOrderCode;
  _PayosSuccessReceipt? _queuedSuccess;
  DialogRoute<void>? _qrRoute;
  NavigatorState? _qrNavigator;

  @override
  void initState() {
    super.initState();
    _latestInvoice = widget.invoice;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant TenantPayosCheckoutButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.invoice.id != widget.invoice.id) {
      _checkout = null;
      _completedOrderCode = null;
    }
    _latestInvoice = widget.invoice;
    _tryCompleteFromInvoice(widget.invoice);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _checkout != null &&
        !_statusRequestInFlight &&
        mounted) {
      _requestStatus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<PayosPaymentCubit, PayosPaymentState>(
        listener: _onPaymentState,
        builder: (context, state) {
          final invoice = _latestInvoice ?? widget.invoice;
          if (invoice.remaining <= 0 ||
              invoice.status == TenantBillStatus.paid) {
            return const SizedBox.shrink();
          }
          final busy = state is PayosPaymentBusy;
          final checking = busy && _statusRequestInFlight;
          return SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => context.read<PayosPaymentCubit>().createCheckout(
                      invoice.id,
                    ),
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.credit_card_rounded),
              label: Text(
                checking
                    ? 'Đang kiểm tra thanh toán…'
                    : busy
                    ? 'Đang tạo yêu cầu thanh toán…'
                    : 'Thanh toán online',
              ),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            ),
          );
        },
      );

  void _onPaymentState(BuildContext context, PayosPaymentState state) {
    if (state is PayosCheckoutLoaded &&
        state.invoiceId == widget.invoice.id &&
        state.checkout.status == 'PENDING') {
      _checkout = state.checkout;
      _completedOrderCode = null;
      unawaited(_showCheckout(state.checkout));
      return;
    }
    if (state is PayosStatusLoaded && state.invoiceId == widget.invoice.id) {
      _statusRequestInFlight = false;
      widget.onStatusRefreshed?.call();
      final checkout = _checkout;
      if (checkout != null &&
          state.status.orderCode == checkout.orderCode &&
          state.status.status == 'PAID' &&
          state.status.remainingAmount == 0 &&
          state.status.paidAmount != null &&
          state.status.paidAmount! >= checkout.amount) {
        _tryCompleteFromInvoice(_latestInvoice);
        return;
      }
      if (state.status.status == 'CANCELLED' ||
          state.status.status == 'EXPIRED' ||
          state.status.status == 'FAILED') {
        _closeQrDialog();
        _checkout = null;
      }
      if (_presentingSuccess ||
          _queuedSuccess?.orderCode == state.status.orderCode) {
        return;
      }
      if (_qrDialogOpen &&
          (state.status.status == 'PENDING' ||
              state.status.status == 'PARTIALLY_PAID' ||
              state.status.status == 'UNDERPAID' ||
              state.status.status == 'PAID')) {
        return;
      }
      if (_completedOrderCode == null ||
          _completedOrderCode != state.status.orderCode) {
        final status = state.status;
        final message = switch (status.status) {
          'NO_ACTIVE_ORDER' =>
            'Chưa có yêu cầu thanh toán online đang hoạt động.',
          'CANCELLED' => 'Yêu cầu thanh toán đã bị hủy.',
          'EXPIRED' => 'Mã QR thanh toán đã hết hạn.',
          'FAILED' => 'Yêu cầu thanh toán không thành công.',
          _ =>
            'Trạng thái thanh toán: ${_statusLabel(status.status)} · Đã trả ${formatVnd(status.paidAmount ?? 0)} · Còn ${formatVnd(status.remainingAmount ?? 0)}',
        };
        _showMessage(message);
      }
      return;
    }
    if (state is PayosPaymentFailure) {
      _statusRequestInFlight = false;
      _showMessage(state.message);
    }
  }

  void _requestStatus() {
    if (_statusRequestInFlight || _checkout == null || !mounted) return;
    _statusRequestInFlight = true;
    context.read<PayosPaymentCubit>().refreshStatus(widget.invoice.id);
  }

  Future<void> _showCheckout(PayosCheckout checkout) async {
    if (!mounted ||
        _qrDialogOpen ||
        checkout.orderCode == _completedOrderCode) {
      return;
    }
    _qrDialogOpen = true;
    final route = DialogRoute<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Thanh toán hóa đơn'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Mã đơn ${checkout.orderCode} · ${formatVnd(checkout.amount)}',
                textAlign: TextAlign.center,
              ),
              if (checkout.qrCode case final qr? when qr.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(10),
                  child: QrImageView(data: qr, size: 210),
                ),
              ],
              if (checkout.checkoutUrl case final url? when url.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri.tryParse(url);
                    if (uri == null ||
                        uri.scheme != 'https' ||
                        !await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        )) {
                      if (dialogContext.mounted) {
                        _showMessage(
                          'Không mở được trang thanh toán. Hãy dùng mã QR.',
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Mở trang thanh toán'),
                ),
              ],
              const SizedBox(height: 8),
              BlocBuilder<PayosPaymentCubit, PayosPaymentState>(
                builder: (context, state) {
                  String? statusMessage;
                  if (state is PayosPaymentBusy && _statusRequestInFlight) {
                    statusMessage = 'Đang kiểm tra trạng thái thanh toán…';
                  } else if (state is PayosStatusLoaded &&
                      state.invoiceId == widget.invoice.id &&
                      (state.status.orderCode == null ||
                          state.status.orderCode == checkout.orderCode)) {
                    statusMessage = switch (state.status.status) {
                      'PENDING' =>
                        'Trạng thái thanh toán: Đang chờ thanh toán · Đã trả ${formatVnd(state.status.paidAmount ?? 0)} · Còn ${formatVnd(state.status.remainingAmount ?? checkout.amount)}',
                      'PARTIALLY_PAID' || 'UNDERPAID' =>
                        'Đã thanh toán một phần · Đã trả ${formatVnd(state.status.paidAmount ?? 0)} · Còn ${formatVnd(state.status.remainingAmount ?? checkout.amount)}',
                      'PAID' => 'PayOS đã xác nhận. Đang đồng bộ hóa đơn…',
                      'CANCELLED' => 'Yêu cầu thanh toán đã bị hủy.',
                      'EXPIRED' => 'Mã QR thanh toán đã hết hạn.',
                      'FAILED' => 'Yêu cầu thanh toán không thành công.',
                      _ => null,
                    };
                  }
                  return Text(
                    statusMessage ??
                        'Chỉ trạng thái xác nhận từ Backend mới cập nhật hóa đơn.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Đóng'),
          ),
          TextButton(
            onPressed: _statusRequestInFlight ? null : _requestStatus,
            child: Text(
              _statusRequestInFlight ? 'Đang kiểm tra…' : 'Kiểm tra trạng thái',
            ),
          ),
        ],
      ),
    );
    final navigator = Navigator.of(context, rootNavigator: true);
    _qrRoute = route;
    _qrNavigator = navigator;
    await navigator.push(route);
    _qrDialogOpen = false;
    if (identical(_qrRoute, route)) _qrRoute = null;
    final queued = _queuedSuccess;
    _queuedSuccess = null;
    if (queued != null && mounted) {
      unawaited(
        _presentSuccess(
          orderCode: queued.orderCode,
          amount: queued.amount,
          paidAt: queued.paidAt,
          remaining: queued.remaining,
        ),
      );
    }
  }

  void _tryCompleteFromInvoice(TenantBillInvoice? invoice) {
    final checkout = _checkout;
    if (!mounted ||
        _presentingSuccess ||
        checkout == null ||
        invoice == null ||
        invoice.id != widget.invoice.id ||
        invoice.status != TenantBillStatus.paid ||
        invoice.remaining != 0) {
      return;
    }
    final matchingPayments = invoice.payments
        .where(
          (payment) =>
              payment.paymentMethod == 'PAYOS' &&
              payment.providerOrderCode == checkout.orderCode,
        )
        .toList(growable: false);
    final amountPaid = matchingPayments.fold<int>(
      0,
      (sum, payment) => sum + payment.amount,
    );
    if (amountPaid != checkout.amount || matchingPayments.isEmpty) {
      _closeQrDialog();
      _checkout = null;
      _showMessage(
        'Hóa đơn đã được cập nhật nhưng không khớp payment order payOS đang mở. Kiểm tra lịch sử thanh toán trước khi tiếp tục.',
      );
      return;
    }
    matchingPayments.sort((a, b) => b.paidAt.compareTo(a.paidAt));
    _presentSuccess(
      orderCode: checkout.orderCode,
      amount: amountPaid,
      paidAt: matchingPayments.first.paidAt,
      remaining: invoice.remaining,
    );
  }

  Future<void> _presentSuccess({
    required int orderCode,
    required int amount,
    required DateTime paidAt,
    required int remaining,
  }) async {
    if (!mounted || _presentingSuccess || _completedOrderCode == orderCode) {
      return;
    }
    if (_qrDialogOpen) {
      if (_queuedSuccess?.orderCode == orderCode) return;
      _queuedSuccess = _PayosSuccessReceipt(
        orderCode: orderCode,
        amount: amount,
        paidAt: paidAt,
        remaining: remaining,
      );
      final route = _qrRoute;
      final navigator = _qrNavigator;
      if (route != null && route.isActive && navigator?.mounted == true) {
        navigator!.removeRoute(route);
      }
      return;
    }
    _presentingSuccess = true;
    _completedOrderCode = orderCode;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final successColor = theme.colorScheme.tertiary;
        return AlertDialog(
          content: TweenAnimationBuilder<double>(
            tween: Tween(begin: .92, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, scale, child) => Opacity(
              opacity: scale.clamp(0, 1),
              child: Transform.scale(scale: scale, child: child),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded, color: successColor, size: 58),
                const SizedBox(height: 12),
                Text(
                  'Thanh toán thành công',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                _SuccessLine(
                  label: 'Số tiền vừa trả',
                  value: formatVnd(amount),
                ),
                _SuccessLine(label: 'Mã đơn', value: '$orderCode'),
                const _SuccessLine(
                  label: 'Phương thức',
                  value: 'Thanh toán online · payOS',
                ),
                _SuccessLine(label: 'Thời gian', value: _paidAtLabel(paidAt)),
                _SuccessLine(label: 'Còn lại', value: formatVnd(remaining)),
                _SuccessLine(label: 'Trạng thái', value: 'Đã thanh toán'),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Hoàn tất'),
            ),
          ],
        );
      },
    );
    _presentingSuccess = false;
    if (mounted) {
      setState(() {
        _checkout = null;
        _statusRequestInFlight = false;
      });
    }
  }

  void _closeQrDialog() {
    if (!_qrDialogOpen || !mounted) return;
    _qrDialogOpen = false;
    final route = _qrRoute;
    final navigator = _qrNavigator;
    if (route != null && route.isActive && navigator?.mounted == true) {
      navigator!.removeRoute(route);
    }
  }

  void _showMessage(String message) {
    if (!mounted || _presentingSuccess) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String _paidAtLabel(DateTime value) {
    final local = value.toLocal();
    final date = formatDate(local);
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date · $time';
  }

  static String _statusLabel(String status) => switch (status) {
    'PAID' => 'Đã thanh toán',
    'PARTIALLY_PAID' || 'UNDERPAID' => 'Đã thanh toán một phần',
    'PENDING' => 'Đang chờ thanh toán',
    'CANCELLED' => 'Đã hủy',
    'EXPIRED' => 'Đã hết hạn',
    _ => status,
  };
}

class _PayosSuccessReceipt {
  const _PayosSuccessReceipt({
    required this.orderCode,
    required this.amount,
    required this.paidAt,
    required this.remaining,
  });

  final int orderCode;
  final int amount;
  final DateTime paidAt;
  final int remaining;
}

class _SuccessLine extends StatelessWidget {
  const _SuccessLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
