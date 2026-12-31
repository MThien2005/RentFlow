import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';

import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_invoice.dart';
import '../bloc/owner_bill_detail_cubit.dart';
import '../widgets/owner_bill_widgets.dart';
import '../../../payment/presentation/widgets/owner_cancel_payos_checkout_button.dart';
import '../../../../core/utils/payment_method_label.dart';

class OwnerBillDetailPage extends StatelessWidget {
  const OwnerBillDetailPage({
    this.canMarkPaid = true,
    this.canDelete = true,
    super.key,
  });

  final bool canMarkPaid;
  final bool canDelete;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocConsumer<OwnerBillDetailCubit, OwnerBillDetailState>(
      listener: (context, state) {
        if (state is OwnerBillDetailLoaded && state.notice != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.notice!)));
        }
      },
      builder: (context, state) => Scaffold(
        backgroundColor: palette.background,
        appBar: ownerAppBar(context, 'Chi tiết hóa đơn'),
        body: switch (state) {
          OwnerBillDetailLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerBillDetailFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerBillDetailCubit>().load(),
          ),
          OwnerBillDetailLoaded() => _Body(
            state: state,
            canMarkPaid: canMarkPaid,
            canDelete: canDelete,
          ),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.canMarkPaid,
    required this.canDelete,
  });

  final OwnerBillDetailLoaded state;
  final bool canMarkPaid;
  final bool canDelete;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final invoice = state.invoice;
    final status = invoice.stateAt(DateTime.now());
    final statusColor = ownerInvoiceStateColor(palette, status);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OwnerDetailHeader(
                  icon: Icons.description_outlined,
                  title: 'Hóa đơn ${ownerPeriodLabel(invoice)}',
                  subtitle: '${invoice.tenantName} · Phòng ${invoice.roomCode}',
                  badge: OwnerPill(
                    label: ownerInvoiceStateLabel(status),
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 20),
                const RenterGroupTitle(
                  icon: Icons.info_outline_rounded,
                  title: 'Thông tin chung',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Người thuê',
                      value: invoice.tenantName,
                    ),
                    RenterInfoRow(
                      icon: Icons.meeting_room_outlined,
                      label: 'Phòng',
                      value: '${invoice.roomCode} · ${invoice.propertyName}',
                    ),
                    RenterInfoRow(
                      icon: Icons.event_note_outlined,
                      label: 'Kỳ thanh toán',
                      value: ownerPeriodRange(invoice),
                    ),
                    RenterInfoRow(
                      icon: Icons.edit_calendar_outlined,
                      label: 'Ngày lập',
                      value: formatDate(invoice.createdAt),
                    ),
                    RenterInfoRow(
                      icon: Icons.timer_outlined,
                      label: 'Hạn thanh toán',
                      value: formatDate(invoice.dueDate),
                      valueColor: status == OwnerInvoiceState.overdue
                          ? palette.red
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.receipt_long_outlined,
                  title: 'Chi tiết thanh toán',
                ),
                _Lines(invoice: invoice),
                const SizedBox(height: 12),
                _Total(invoice: invoice),
                const SizedBox(height: 12),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.check_circle_outline_rounded,
                      label: 'Đã thanh toán',
                      value: formatVnd(invoice.paidAmount),
                      valueColor: palette.green,
                    ),
                    RenterInfoRow(
                      icon: Icons.hourglass_bottom_rounded,
                      label: 'Còn lại',
                      value: formatVnd(invoice.remaining),
                      valueColor: invoice.remaining > 0 ? palette.red : null,
                    ),
                  ],
                ),
                if (invoice.payments.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const RenterGroupTitle(
                    icon: Icons.history_rounded,
                    title: 'Lịch sử giao dịch',
                  ),
                  RenterInfoGroup(
                    rows: [
                      for (final payment in invoice.payments)
                        RenterInfoRow(
                          icon: Icons.payments_outlined,
                          label: [
                            '${formatDate(payment.paidAt)} ${payment.paidAt.hour.toString().padLeft(2, '0')}:${payment.paidAt.minute.toString().padLeft(2, '0')} · ${paymentMethodLabel(payment.method)}',
                            'Xác nhận bởi: ${payment.confirmedBy}',
                            if (payment.note.isNotEmpty) payment.note,
                          ].join('\n'),
                          value: formatVnd(payment.amount),
                          valueColor: palette.green,
                        ),
                    ],
                  ),
                ],
                if (invoice.remaining > 0 && canMarkPaid) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: state.updating
                        ? null
                        : () => _recordPayment(context),
                    icon: state.updating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.credit_score_rounded),
                    label: const Text('Xác nhận thanh toán'),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.blue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OwnerCancelPayosCheckoutButton(
                    invoiceId: invoice.id,
                    onStatusRefreshed: () =>
                        context.read<OwnerBillDetailCubit>().load(),
                  ),
                ],
                if (canDelete) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: state.updating ? null : () => _delete(context),
                    icon: state.updating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline_rounded),
                    label: const Text('Xóa hóa đơn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.red,
                      side: BorderSide(
                        color: palette.red.withValues(alpha: .7),
                      ),
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _recordPayment(BuildContext context) async {
    final cubit = context.read<OwnerBillDetailCubit>();
    await showDialog<void>(
      context: context,
      builder: (_) => _CashPaymentDialog(
        invoice: state.invoice,
        onSubmit:
            ({
              required paymentId,
              required amount,
              required paidAt,
              required note,
            }) => cubit.recordPayment(
              paymentId: paymentId,
              amount: amount,
              paidAt: paidAt,
              note: note,
            ),
      ),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _OwnerInvoiceDeleteDialog(
        invoice: state.invoice,
        cubit: context.read<OwnerBillDetailCubit>(),
      ),
    );
    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }
}

class _OwnerInvoiceDeleteDialog extends StatefulWidget {
  const _OwnerInvoiceDeleteDialog({required this.invoice, required this.cubit});

  final OwnerInvoice invoice;
  final OwnerBillDetailCubit cubit;

  @override
  State<_OwnerInvoiceDeleteDialog> createState() =>
      _OwnerInvoiceDeleteDialogState();
}

class _OwnerInvoiceDeleteDialogState extends State<_OwnerInvoiceDeleteDialog> {
  final _reasonController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final deleted = await widget.cubit.deleteInvoice(
      reason: _reasonController.text.trim(),
    );
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    final current = widget.cubit.state;
    setState(() {
      _submitting = false;
      _error = current is OwnerBillDetailLoaded
          ? current.notice ?? 'Không thể xóa hóa đơn. Hãy tải lại và thử lại.'
          : 'Không thể xóa hóa đơn. Hãy tải lại và thử lại.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final hasPayment = widget.invoice.paidAmount > 0;
    final reasonValid =
        !hasPayment || _reasonController.text.trim().length >= 5;
    return AlertDialog(
      title: Text(
        hasPayment ? 'Xóa hóa đơn đã phát sinh thanh toán?' : 'Xóa hóa đơn?',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!hasPayment)
              const Text('Bạn có chắc chắn muốn xóa hóa đơn này không?')
            else ...[
              _deleteSummaryLine('Mã hóa đơn', widget.invoice.code),
              _deleteSummaryLine('Phòng', widget.invoice.roomCode),
              _deleteSummaryLine(
                'Kỳ hóa đơn',
                ownerPeriodLabel(widget.invoice),
              ),
              _deleteSummaryLine(
                'Tổng tiền',
                '${formatVnd(widget.invoice.total)} đ',
              ),
              _deleteSummaryLine(
                'Đã thanh toán',
                '${formatVnd(widget.invoice.paidAmount)} đ',
              ),
              const SizedBox(height: 10),
              Text(
                'Hóa đơn sẽ bị hủy khỏi dữ liệu đang hoạt động và ảnh hưởng đến thống kê tài chính. Các giao dịch đã nhận vẫn được lưu trong lịch sử. Thao tác này không tự động hoàn tiền cho người thuê.',
                style: TextStyle(color: palette.muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reasonController,
                enabled: !_submitting,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Lý do xóa *',
                  hintText: 'Nhập ít nhất 5 ký tự',
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: palette.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton.icon(
          onPressed: _submitting || !reasonValid ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.delete_outline_rounded),
          label: const Text('Xóa hóa đơn'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.red,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}

Widget _deleteSummaryLine(String label, String value) => Padding(
  padding: const EdgeInsets.only(bottom: 5),
  child: Text('$label: $value'),
);

class _CashPaymentDialog extends StatefulWidget {
  const _CashPaymentDialog({required this.invoice, required this.onSubmit});

  final OwnerInvoice invoice;
  final Future<bool> Function({
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  })
  onSubmit;

  @override
  State<_CashPaymentDialog> createState() => _CashPaymentDialogState();
}

class _CashPaymentDialogState extends State<_CashPaymentDialog> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late final String _paymentId;
  DateTime _paidAt = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: '${widget.invoice.remaining}');
    _note = TextEditingController();
    _paymentId =
        'cash_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _amountValue => int.tryParse(_amount.text.trim());

  bool get _validAmount {
    final amount = _amountValue;
    return amount != null && amount > 0 && amount <= widget.invoice.remaining;
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return AlertDialog(
      title: const Text('Xác nhận thanh toán tiền mặt'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _summary('Tổng hóa đơn', widget.invoice.total),
            _summary('Đã thanh toán', widget.invoice.paidAmount),
            _summary('Còn lại', widget.invoice.remaining),
            const SizedBox(height: 12),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Phương thức thanh toán'),
              subtitle: Text('Tiền mặt'),
              leading: Icon(Icons.payments_outlined),
            ),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Số tiền đã nhận (đ)',
                errorText: _amount.text.isEmpty || _validAmount
                    ? null
                    : 'Nhập số tiền lớn hơn 0 và không vượt số dư.',
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _saving
                    ? null
                    : () => setState(
                        () => _amount.text = '${widget.invoice.remaining}',
                      ),
                child: const Text('Thanh toán toàn bộ'),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ngày thanh toán'),
              subtitle: Text(formatDate(_paidAt)),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: _saving ? null : _selectDate,
            ),
            TextField(
              controller: _note,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ghi chú (không bắt buộc)',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: palette.red)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: !_validAmount || _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Xác nhận đã nhận tiền'),
        ),
      ],
    );
  }

  Widget _summary(String label, int value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          formatVnd(value),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final initial = _paidAt.isAfter(today) ? today : _paidAt;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked != null && mounted) setState(() => _paidAt = picked);
  }

  Future<void> _submit() async {
    final amount = _amountValue;
    if (amount == null || !_validAmount) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.onSubmit(
      paymentId: _paymentId,
      amount: amount,
      paidAt: _paidAt,
      note: _note.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = 'Không thể ghi nhận khoản tiền. Kiểm tra kết nối rồi thử lại.';
      });
    }
  }
}

class _Lines extends StatelessWidget {
  const _Lines({required this.invoice});

  final OwnerInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return RoomPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          for (var i = 0; i < invoice.lines.length; i++) ...[
            if (i > 0) Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    ownerFeeTypeIcon(invoice.lines[i].feeType),
                    color: palette.muted,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invoice.lines[i].chargeKind == 'DISCOUNT'
                              ? 'Giảm giá · ${invoice.lines[i].description}'
                              : invoice.lines[i].chargeKind == 'SURCHARGE'
                              ? 'Phụ phí · ${invoice.lines[i].description}'
                              : invoice.lines[i].description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          invoice.lines[i].detail ??
                              '${ownerFeeTypeLabel(invoice.lines[i].feeType)} · '
                                  '${invoice.lines[i].quantity} × '
                                  '${formatVnd(invoice.lines[i].unitPrice)}'
                                  '${invoice.lines[i].unit == null ? '' : ' / ${invoice.lines[i].unit}'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                        if (invoice.lines[i].previousReading != null &&
                            invoice.lines[i].currentReading != null)
                          Text(
                            'Chỉ số: ${invoice.lines[i].previousReading} → ${invoice.lines[i].currentReading} ${invoice.lines[i].unit ?? ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.secondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${invoice.lines[i].chargeKind == 'DISCOUNT' ? '−' : ''}${formatVnd(invoice.lines[i].amount.abs())}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.invoice});

  final OwnerInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: palette.blue.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.blue.withValues(alpha: .6)),
      ),
      child: Row(
        children: [
          Text(
            'Tổng cộng',
            style: theme.textTheme.titleSmall?.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Text(
            formatVnd(invoice.total),
            style: theme.textTheme.titleMedium?.copyWith(
              color: palette.blue,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
