import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_invoice.dart';
import '../bloc/owner_bill_detail_cubit.dart';
import '../widgets/owner_bill_widgets.dart';

class OwnerBillDetailPage extends StatelessWidget {
  const OwnerBillDetailPage({this.canMarkPaid = true, super.key});

  final bool canMarkPaid;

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
          ),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state, required this.canMarkPaid});

  final OwnerBillDetailLoaded state;
  final bool canMarkPaid;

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
                  title: invoice.code,
                  subtitle: 'Kỳ thanh toán: ${ownerPeriodLabel(invoice)}',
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
                      icon: Icons.tag_rounded,
                      label: 'Mã hóa đơn',
                      value: invoice.code,
                    ),
                    RenterInfoRow(
                      icon: Icons.description_outlined,
                      label: 'Hợp đồng',
                      value: invoice.contractId,
                    ),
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
                      value: '${formatVnd(invoice.paidAmount)}đ',
                      valueColor: palette.green,
                    ),
                    RenterInfoRow(
                      icon: Icons.hourglass_bottom_rounded,
                      label: 'Còn lại',
                      value: '${formatVnd(invoice.remaining)}đ',
                      valueColor: invoice.remaining > 0 ? palette.red : null,
                    ),
                  ],
                ),
                if (invoice.paid && invoice.paidAt != null) ...[
                  const SizedBox(height: 22),
                  const RenterGroupTitle(
                    icon: Icons.history_rounded,
                    title: 'Lịch sử giao dịch',
                  ),
                  RenterInfoGroup(
                    rows: [
                      RenterInfoRow(
                        icon: Icons.payments_outlined,
                        label: formatDate(invoice.paidAt!),
                        value: '${formatVnd(invoice.total)}đ',
                        valueColor: palette.green,
                      ),
                    ],
                  ),
                ],
                if (!invoice.paid && canMarkPaid) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: state.updating ? null : () => _confirm(context),
                    icon: state.updating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.credit_score_rounded),
                    label: const Text('Đánh dấu đã thanh toán'),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.blue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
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

  Future<void> _confirm(BuildContext context) async {
    final cubit = context.read<OwnerBillDetailCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận thanh toán'),
        content: Text(
          'Đánh dấu hóa đơn ${state.invoice.code} là đã thanh toán '
          '${formatVnd(state.invoice.total)}đ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (ok == true) cubit.markPaid();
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
                          invoice.lines[i].description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${ownerFeeTypeLabel(invoice.lines[i].feeType)} · '
                          '${invoice.lines[i].quantity} × '
                          '${formatVnd(invoice.lines[i].unitPrice)}đ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                        if (invoice.lines[i].utilityReadingId != null ||
                            invoice.lines[i].serviceId != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (invoice.lines[i].serviceId != null)
                                  'Dịch vụ: ${invoice.lines[i].serviceId}',
                                if (invoice.lines[i].utilityReadingId != null)
                                  'Chỉ số: ${invoice.lines[i].utilityReadingId}',
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${formatVnd(invoice.lines[i].amount)}đ',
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
            '${formatVnd(invoice.total)}đ',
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
