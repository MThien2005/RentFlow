import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/vn_format.dart';
import '../../../bill/domain/entities/invoice_creation.dart';
import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../room/presentation/widgets/room_ui.dart'
    hide formatDate, formatVnd;
import '../../domain/entities/owner_contract.dart';
import '../bloc/contract_termination_cubit.dart';

class ContractTerminationPage extends StatefulWidget {
  const ContractTerminationPage({required this.contractId, super.key});

  final String contractId;

  @override
  State<ContractTerminationPage> createState() =>
      _ContractTerminationPageState();
}

class _ContractTerminationPageState extends State<ContractTerminationPage> {
  final _reason = TextEditingController();
  final _note = TextEditingController();
  final _depositReceived = TextEditingController();
  final _deduction = TextEditingController(text: '0');
  final _deductionReason = TextEditingController();
  final _settlementNote = TextEditingController();
  DateTime _actualEndDate = DateTime.now();
  bool _refundConfirmed = false;
  bool _noAdditionalInvoiceConfirmed = false;
  String? _finalInvoiceId;

  @override
  void dispose() {
    _reason.dispose();
    _note.dispose();
    _depositReceived.dispose();
    _deduction.dispose();
    _deductionReason.dispose();
    _settlementNote.dispose();
    super.dispose();
  }

  int? get _received => parseVndAmount(_depositReceived.text);
  int? get _deducted => parseVndAmount(_deduction.text);
  int? get _refund =>
      _received == null || _deducted == null ? null : _received! - _deducted!;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return BlocListener<ContractTerminationCubit, ContractTerminationState>(
      listener: (context, state) {
        if (state is ContractTerminationSuccess) {
          Navigator.of(context).pop(true);
        }
      },
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          title: const Text('Thanh lý hợp đồng'),
          backgroundColor: palette.background,
          foregroundColor: palette.text,
        ),
        body: BlocBuilder<ContractTerminationCubit, ContractTerminationState>(
          builder: (context, state) => switch (state) {
            ContractTerminationLoading() => Center(
              child: CircularProgressIndicator(color: palette.blue),
            ),
            ContractTerminationFailure(:final message, :final contract) =>
              contract == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(message, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () =>
                                context.read<ContractTerminationCubit>().load(),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    )
                  : _form(context, contract, const [], message: message),
            ContractTerminationSaving(:final contract) => _form(
              context,
              contract,
              const [],
              saving: true,
            ),
            ContractTerminationReady(
              :final contract,
              :final outstandingInvoices,
              :final invoices,
              :final preview,
            ) =>
              _form(
                context,
                contract,
                outstandingInvoices,
                invoices: invoices,
                serverAllowsTermination: preview.canTerminate,
                message: preview.canTerminate || preview.blockers.isEmpty
                    ? null
                    : preview.blockers.first.message,
              ),
            ContractTerminationSuccess() => const Center(
              child: CircularProgressIndicator(),
            ),
          },
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    OwnerContract contract,
    List<OwnerInvoice> outstanding, {
    String? message,
    bool saving = false,
    bool serverAllowsTermination = false,
    List<OwnerInvoice> invoices = const [],
  }) {
    final palette = RoomPalette.of(context);
    final finalInvoice = invoices
        .where((invoice) => invoice.finalSettlement)
        .firstOrNull;
    final sourceInvoice = invoices
        .where(
          (invoice) =>
              !invoice.finalSettlement &&
              invoice.contractId == contract.contractId &&
              invoice.periodStart.year == _actualEndDate.year &&
              invoice.periodStart.month == _actualEndDate.month,
        )
        .firstOrNull;
    final canSettle =
        !contract.contractEnded &&
        outstanding.isEmpty &&
        serverAllowsTermination &&
        (_noAdditionalInvoiceConfirmed ||
            _finalInvoiceId != null ||
            finalInvoice != null) &&
        !saving &&
        message == null;
    final refund = _refund;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          RoomPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Thông tin hợp đồng',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _info(context, 'Mã hợp đồng', contract.contractId),
                _info(
                  context,
                  'Nhà trọ / phòng',
                  '${contract.propertyName} · ${contract.roomCode}',
                ),
                _info(context, 'Người thuê', contract.tenantName),
                _info(
                  context,
                  'Thời hạn',
                  '${formatDate(contract.moveInDate)} – ${formatDate(contract.endDate)}',
                ),
                _info(
                  context,
                  'Giá thuê',
                  '${formatVnd(contract.monthlyRent)}/tháng',
                ),
                _info(
                  context,
                  'Tiền cọc theo hợp đồng',
                  formatVnd(contract.depositAmount),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _section(context, 'Hóa đơn chưa thanh toán'),
          if (outstanding.isEmpty)
            RoomPanel(
              child: Text(
                'Không có hóa đơn còn số dư. Hóa đơn và lịch sử thanh toán sẽ được giữ nguyên.',
                style: TextStyle(color: palette.secondary),
              ),
            )
          else ...[
            RoomPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cần xử lý đủ số dư trước khi thanh lý. Thanh lý không tự đánh dấu hóa đơn đã trả.',
                    style: TextStyle(color: palette.secondary),
                  ),
                  const SizedBox(height: 8),
                  for (final invoice in outstanding)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Kỳ ${invoice.periodStart.month}/${invoice.periodStart.year}',
                        style: TextStyle(color: palette.text),
                      ),
                      subtitle: Text(
                        'Còn lại ${formatVnd(invoice.remaining)}',
                        style: TextStyle(color: palette.secondary),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: palette.secondary,
                      ),
                      onTap: () => Navigator.of(
                        context,
                      ).pushNamed(AppRoutes.billDetails, arguments: invoice.id),
                    ),
                ],
              ),
            ),
          ],
          if (sourceInvoice != null) ...[
            const SizedBox(height: 8),
            RoomPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hóa đơn định kỳ đã phát hành',
                    style: TextStyle(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _info(
                    context,
                    'Kỳ ${sourceInvoice.periodStart.month}/${sourceInvoice.periodStart.year}',
                    formatVnd(sourceInvoice.total),
                  ),
                  _info(
                    context,
                    'Đã thanh toán',
                    formatVnd(sourceInvoice.paidAmount),
                  ),
                  _info(context, 'Còn lại', formatVnd(sourceInvoice.remaining)),
                  Text(
                    'Hóa đơn bổ sung chỉ gồm khoản phát sinh Owner nhập. Hãy đối chiếu và xác nhận không tính trùng.',
                    style: TextStyle(color: palette.secondary),
                  ),
                ],
              ),
            ),
          ],
          if (finalInvoice != null)
            _finalInvoiceSummary(
              context,
              finalInvoice.id,
              finalInvoice,
              palette,
            ),
          if (finalInvoice == null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final result = await Navigator.of(context)
                          .pushNamed<String>(
                            AppRoutes.billCreate,
                            arguments: InvoiceCreationRouteArguments(
                              propertyId: contract.propertyId,
                              roomId: contract.roomId,
                              contractId: contract.contractId,
                              tenantId: contract.representativeTenantId,
                              finalSettlementMoveOutDate: _actualEndDate,
                              finalSettlementSourceInvoiceId: sourceInvoice?.id,
                              finalSettlementSourceInvoiceTotal:
                                  sourceInvoice?.total,
                              finalSettlementSourceInvoicePaid:
                                  sourceInvoice?.paidAmount,
                              finalSettlementSourceInvoiceRemaining:
                                  sourceInvoice?.remaining,
                            ),
                          );
                      if (context.mounted) {
                        if (result != null) {
                          setState(() {
                            _finalInvoiceId = result;
                            _noAdditionalInvoiceConfirmed = false;
                          });
                        }
                        context.read<ContractTerminationCubit>().load();
                      }
                    },
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Tạo hóa đơn tất toán'),
            ),
            CheckboxListTile(
              key: const Key('contractNoFinalInvoiceConfirmation'),
              value: _noAdditionalInvoiceConfirmed,
              onChanged: saving
                  ? null
                  : (value) => setState(() {
                      _noAdditionalInvoiceConfirmed = value ?? false;
                      if (_noAdditionalInvoiceConfirmed) _finalInvoiceId = null;
                    }),
              title: const Text('Không tạo hóa đơn'),
              subtitle: const Text(
                'Xác nhận các hóa đơn hiện có đã được thanh toán và không cần thu thêm khoản nào.',
              ),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            if (_finalInvoiceId case final String invoiceId)
              _finalInvoiceSummary(
                context,
                invoiceId,
                invoices
                    .where((invoice) => invoice.id == invoiceId)
                    .firstOrNull,
                palette,
              ),
          ],
          const SizedBox(height: 16),
          _section(context, 'Thông tin thanh lý'),
          _dateField(context),
          _field(context, _reason, label: 'Lý do thanh lý', maxLines: 2),
          _field(context, _note, label: 'Ghi chú', maxLines: 3),
          const SizedBox(height: 12),
          _section(context, 'Quyết toán tiền cọc'),
          Text(
            'Nhập tiền cọc thực tế đã nhận; số ghi trong hợp đồng không được tự coi là đã thu.',
            style: TextStyle(color: palette.secondary),
          ),
          const SizedBox(height: 10),
          _field(
            context,
            _depositReceived,
            label: 'Tiền cọc thực tế đã nhận (đ)',
            currency: true,
            onChanged: (_) => setState(() {}),
          ),
          _field(
            context,
            _deduction,
            label: 'Khoản khấu trừ (đ)',
            currency: true,
            onChanged: (_) => setState(() {}),
          ),
          if ((_deducted ?? 0) > 0)
            _field(
              context,
              _deductionReason,
              label: 'Lý do khấu trừ',
              maxLines: 2,
            ),
          RoomPanel(
            child: Column(
              children: [
                _info(
                  context,
                  'Tiền cọc thực tế đã nhận',
                  _received == null ? 'Chưa nhập' : formatVnd(_received!),
                ),
                _info(
                  context,
                  'Khoản khấu trừ',
                  _deducted == null ? 'Chưa nhập' : formatVnd(_deducted!),
                ),
                _info(
                  context,
                  'Tiền hoàn trả',
                  refund == null || refund < 0
                      ? 'Chưa hợp lệ'
                      : formatVnd(refund),
                ),
              ],
            ),
          ),
          if ((refund ?? 0) > 0)
            CheckboxListTile(
              value: _refundConfirmed,
              onChanged: saving
                  ? null
                  : (value) =>
                        setState(() => _refundConfirmed = value ?? false),
              title: const Text(
                'Tôi xác nhận đã hoàn trả số tiền trên cho người thuê',
              ),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          _field(
            context,
            _settlementNote,
            label: 'Ghi chú quyết toán (không bắt buộc)',
            maxLines: 2,
          ),
          if (message != null) ...[
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton.icon(
              onPressed: saving
                  ? null
                  : () => context.read<ContractTerminationCubit>().load(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Kiểm tra lại'),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('contractTerminationSubmitButton'),
            onPressed: canSettle
                ? () => _confirm(
                    context,
                    contract,
                    _received,
                    _deducted,
                    _finalInvoiceId ?? finalInvoice?.id,
                  )
                : null,
            icon: saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.task_alt_rounded),
            label: Text(saving ? 'Đang thanh lý…' : 'Xác nhận thanh lý'),
          ),
          if (contract.contractEnded)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Hợp đồng này đã kết thúc; không thể thanh lý lần nữa.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _finalInvoiceSummary(
    BuildContext context,
    String invoiceId,
    OwnerInvoice? invoice,
    RoomPalette palette,
  ) => RoomPanel(
    child: ListTile(
      key: const Key('contractFinalInvoiceLink'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(
        invoice == null ? 'Hóa đơn tất toán đã lập' : 'Hóa đơn tất toán',
        style: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        invoice == null
            ? 'Đang tải trạng thái hóa đơn…'
            : 'Tổng ${formatVnd(invoice.total)} · Đã trả ${formatVnd(invoice.paidAmount)} · Còn ${formatVnd(invoice.remaining)} · ${_invoiceStatus(invoice)}',
        style: TextStyle(color: palette.secondary),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: palette.secondary),
      onTap: () => Navigator.of(
        context,
      ).pushNamed(AppRoutes.billDetails, arguments: invoiceId),
    ),
  );

  String _invoiceStatus(OwnerInvoice invoice) =>
      switch (invoice.stateAt(DateTime.now())) {
        OwnerInvoiceState.paid => 'Đã thanh toán',
        OwnerInvoiceState.partiallyPaid => 'Thanh toán một phần',
        OwnerInvoiceState.unpaid => 'Chưa thanh toán',
        OwnerInvoiceState.overdue => 'Quá hạn',
      };

  Widget _dateField(BuildContext context) => InkWell(
    onTap: () async {
      final contract = context.read<ContractTerminationCubit>().state;
      final minDate = contract is ContractTerminationReady
          ? contract.contract.moveInDate
          : DateTime(2000);
      final selected = await showDatePicker(
        context: context,
        initialDate: _actualEndDate.isBefore(minDate)
            ? minDate
            : _actualEndDate,
        firstDate: minDate,
        lastDate: DateTime.now(),
      );
      if (selected != null && mounted) {
        setState(() => _actualEndDate = selected);
      }
    },
    child: InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Ngày thanh lý thực tế',
        suffixIcon: Icon(Icons.calendar_month_rounded),
      ),
      child: Text(formatDate(_actualEndDate)),
    ),
  );

  Widget _field(
    BuildContext context,
    TextEditingController controller, {
    required String label,
    bool currency = false,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextField(
      controller: controller,
      enabled:
          context.read<ContractTerminationCubit>().state
              is! ContractTerminationSaving,
      keyboardType: currency ? TextInputType.number : TextInputType.text,
      inputFormatters: currency
          ? [FilteringTextInputFormatter.digitsOnly, const VndInputFormatter()]
          : null,
      maxLines: maxLines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        suffixText: currency ? 'đ' : null,
      ),
    ),
  );

  Future<void> _confirm(
    BuildContext context,
    OwnerContract contract,
    int? received,
    int? deduction,
    String? finalInvoiceId,
  ) async {
    final reason = _reason.text.trim();
    if (received == null ||
        deduction == null ||
        received < 0 ||
        deduction < 0 ||
        deduction > received) {
      _message(context, 'Nhập tiền cọc thực tế và khoản khấu trừ hợp lệ.');
      return;
    }
    if (reason.length < 2 ||
        (deduction > 0 && _deductionReason.text.trim().length < 2)) {
      _message(context, 'Hãy nhập lý do thanh lý và lý do khấu trừ (nếu có).');
      return;
    }
    if (received - deduction > 0 && !_refundConfirmed) {
      _message(context, 'Cần xác nhận đã hoàn trả tiền cọc thực tế.');
      return;
    }
    final cubit = context.read<ContractTerminationCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xác nhận thanh lý hợp đồng?'),
        content: Text(
          'Hợp đồng ${contract.roomCode} sẽ chuyển sang đã thanh lý, phòng được mở lại để cho thuê. Hóa đơn, khoản thanh toán và lịch sử sẽ được giữ nguyên. ${_noAdditionalInvoiceConfirmed ? 'Bạn xác nhận không cần lập thêm hóa đơn tất toán.' : 'Hóa đơn tất toán đã được lập và các hóa đơn hiện có đã thanh toán đủ.'} Tiền hoàn cọc: ${formatVnd(received - deduction)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    cubit.terminate(
      ContractTerminationDraft(
        contractId: contract.contractId,
        actualEndDate: _actualEndDate,
        reason: reason,
        note: _note.text,
        depositReceivedAmount: received,
        depositDeductionAmount: deduction,
        depositDeductionReason: _deductionReason.text,
        depositRefundConfirmed: received == deduction || _refundConfirmed,
        settlementNote: _settlementNote.text,
        finalInvoiceDecision: _noAdditionalInvoiceConfirmed
            ? 'NO_ADDITIONAL_INVOICE'
            : 'FINAL_INVOICE_ISSUED',
        finalInvoiceId: _noAdditionalInvoiceConfirmed ? null : finalInvoiceId,
      ),
    );
  }

  void _message(BuildContext context, String value) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(value)));

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Widget _info(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: RoomPalette.of(context).secondary),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
