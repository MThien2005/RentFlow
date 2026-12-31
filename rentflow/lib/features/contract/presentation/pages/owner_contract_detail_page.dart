import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import '../../../renter/presentation/widgets/renter_widgets.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/network/firebase_environment.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_contract.dart';
import '../bloc/contract_deletion_cubit.dart';
import '../bloc/contract_edit_cubit.dart';
import '../bloc/owner_contract_detail_cubit.dart';
import '../widgets/owner_contract_widgets.dart';
import '../../../tenant/link/presentation/owner_tenant_link_button.dart';

class OwnerContractDetailPage extends StatelessWidget {
  const OwnerContractDetailPage({this.canTerminate = true, super.key});

  final bool canTerminate;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: ownerAppBar(context, 'Chi tiết hợp đồng'),
      body: BlocBuilder<OwnerContractDetailCubit, OwnerContractDetailState>(
        builder: (context, state) => switch (state) {
          OwnerContractDetailLoading() => Center(
            child: CircularProgressIndicator(color: palette.blue),
          ),
          OwnerContractDetailFailure(:final message) => RenterMessage(
            icon: Icons.error_outline_rounded,
            title: message,
            actionLabel: 'Thử lại',
            onAction: () => context.read<OwnerContractDetailCubit>().load(),
          ),
          OwnerContractDetailLoaded(:final contract) => _Body(
            contract: contract,
            canTerminate: canTerminate,
          ),
        },
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({required this.contract, required this.canTerminate});

  final OwnerContract contract;
  final bool canTerminate;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  bool _openingTermination = false;
  bool _deletingContract = false;
  bool _editingContract = false;

  Future<void> _editContract(OwnerContract contract) async {
    if (_editingContract || contract.contractEnded || contract.archived) return;
    setState(() => _editingContract = true);
    final editCubit = context.read<ContractEditCubit>();
    final detailCubit = context.read<OwnerContractDetailCubit>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) =>
            _EditContractDialog(contract: contract, onSave: editCubit.save),
      );
      if (saved == true && mounted) {
        await detailCubit.load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Đã cập nhật hợp đồng.')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _editingContract = false);
    }
  }

  Future<void> _deleteContract(OwnerContract contract) async {
    if (_deletingContract) return;
    setState(() => _deletingContract = true);
    final reasonController = TextEditingController();
    try {
      final preview = await context.read<ContractDeletionCubit>().preview(
        contract.contractId,
      );
      if (!mounted) return;
      final reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(
              preview.action == 'ARCHIVED'
                  ? 'Lưu trữ hợp đồng?'
                  : 'Xóa hợp đồng?',
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Hợp đồng: ${contract.contractId}'),
                    Text('Phòng: ${contract.roomCode}'),
                    Text('Người thuê: ${contract.tenantName}'),
                    Text(
                      'Trạng thái: ${ownerContractStateLabel(contract.stateAt(DateTime.now()))}',
                    ),
                    Text('Ngày kết thúc: ${formatDate(contract.endDate)}'),
                    if (contract.terminationReason?.isNotEmpty == true)
                      Text('Lý do: ${contract.terminationReason}'),
                    const SizedBox(height: 12),
                    Text(
                      preview.action == 'ARCHIVED'
                          ? 'Hợp đồng có lịch sử liên quan. Hệ thống sẽ lưu trữ và giữ nguyên hóa đơn, thanh toán, lịch sử thuê.'
                          : 'Hợp đồng không có dữ liệu nghiệp vụ phụ thuộc và sẽ được xóa vĩnh viễn.',
                    ),
                    if (!preview.canDelete) ...[
                      const SizedBox(height: 12),
                      for (final blocker in preview.blockers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '• $blocker',
                            style: TextStyle(
                              color: Theme.of(dialogContext).colorScheme.error,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('contractLifecycleReasonField'),
                      controller: reasonController,
                      maxLength: 500,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Lý do xóa hợp đồng',
                        hintText: 'Nhập lý do để lưu vào nhật ký thao tác',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Đóng'),
              ),
              if (preview.canDelete)
                FilledButton(
                  key: const Key('confirmContractLifecycleButton'),
                  onPressed: reasonController.text.trim().length < 2
                      ? null
                      : () => Navigator.pop(
                          dialogContext,
                          reasonController.text.trim(),
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  ),
                  child: Text(
                    preview.action == 'ARCHIVED' ? 'Lưu trữ' : 'Xóa hợp đồng',
                  ),
                ),
            ],
          ),
        ),
      );
      if (reason == null || reason.trim().length < 2 || !mounted) return;
      final action = await context.read<ContractDeletionCubit>().delete(
        contract.contractId,
        reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              action == 'ARCHIVED'
                  ? 'Đã lưu trữ hợp đồng, lịch sử vẫn được giữ.'
                  : 'Đã xóa hợp đồng.',
            ),
          ),
        );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Không thể xóa hợp đồng: $error')),
        );
    } finally {
      reasonController.dispose();
      if (mounted) setState(() => _deletingContract = false);
    }
  }

  Future<void> _openTermination(OwnerContract contract) async {
    if (_openingTermination) return;
    if (!FirebaseEnvironment.useHybridBillingApi ||
        !FirebaseEnvironment.useContractBillingSummaries ||
        FirebaseEnvironment.apiBaseUrl.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Thanh lý hợp đồng chưa khả dụng với cấu hình Backend hiện tại.',
            ),
          ),
        );
      return;
    }

    setState(() => _openingTermination = true);
    try {
      final result = await Navigator.of(context).pushNamed<dynamic>(
        AppRoutes.contractTermination,
        arguments: contract.contractId,
      );
      if (result == true && mounted) {
        context.read<OwnerContractDetailCubit>().load();
      }
    } catch (error) {
      debugPrint(
        'Contract termination navigation failed (${error.runtimeType}).',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Không mở được màn hình thanh lý. Vui lòng thử lại.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _openingTermination = false);
    }
  }

  void _soon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature đang được xây dựng.')));
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final contract = widget.contract;
    final state = contract.stateAt(DateTime.now());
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
                  title: contract.contractId,
                  subtitle: 'Hợp đồng thuê phòng',
                  badge: OwnerPill(
                    label: ownerContractStateLabel(state),
                    color: ownerContractStateColor(palette, state),
                  ),
                ),
                const SizedBox(height: 14),
                OwnerTenantLinkButton(
                  tenantId: contract.representativeTenantId,
                  contractId: contract.contractId,
                  canCreateInvitation:
                      !contract.contractEnded &&
                      contract.endDate.isAfter(DateTime.now()),
                ),
                const SizedBox(height: 20),
                const RenterGroupTitle(
                  icon: Icons.article_outlined,
                  title: 'Thông tin hợp đồng',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.tag_rounded,
                      label: 'Mã hợp đồng',
                      value: contract.contractId,
                    ),
                    RenterInfoRow(
                      icon: Icons.verified_outlined,
                      label: 'Trạng thái',
                      value: ownerContractStateLabel(state),
                      valueColor: ownerContractStateColor(palette, state),
                    ),
                    RenterInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Người thuê đại diện',
                      value: contract.tenantName,
                      onTap: () => Navigator.of(context)
                          .pushNamed(
                            AppRoutes.renterDetails,
                            arguments: contract.representativeTenantId,
                          )
                          .then((_) {
                            if (context.mounted) {
                              context.read<OwnerContractDetailCubit>().load();
                            }
                          }),
                    ),
                    RenterInfoRow(
                      icon: Icons.phone_outlined,
                      label: 'Số điện thoại',
                      value: contract.tenantPhone.isEmpty
                          ? 'Chưa cập nhật'
                          : contract.tenantPhone,
                      onTap: () => Navigator.of(context)
                          .pushNamed(
                            AppRoutes.renterDetails,
                            arguments: contract.representativeTenantId,
                          )
                          .then((_) {
                            if (context.mounted) {
                              context.read<OwnerContractDetailCubit>().load();
                            }
                          }),
                    ),
                  ],
                ),
                if (contract.contractEnded && contract.moveOutDate != null) ...[
                  const SizedBox(height: 22),
                  const RenterGroupTitle(
                    icon: Icons.assignment_turned_in_outlined,
                    title: 'Thanh lý và quyết toán',
                  ),
                  RenterInfoGroup(
                    rows: [
                      RenterInfoRow(
                        icon: Icons.event_available_outlined,
                        label: 'Ngày thanh lý thực tế',
                        value: formatDate(contract.moveOutDate!),
                      ),
                      if (contract.terminationReason != null)
                        RenterInfoRow(
                          icon: Icons.info_outline_rounded,
                          label: 'Lý do thanh lý',
                          value: contract.terminationReason!,
                        ),
                      if (contract.depositReceivedAmount != null)
                        RenterInfoRow(
                          icon: Icons.savings_outlined,
                          label: 'Cọc thực tế đã nhận',
                          value: formatVnd(contract.depositReceivedAmount!),
                        ),
                      if (contract.depositDeductionAmount != null)
                        RenterInfoRow(
                          icon: Icons.remove_circle_outline_rounded,
                          label: 'Khấu trừ',
                          value: formatVnd(contract.depositDeductionAmount!),
                        ),
                      if (contract.depositDeductionReason?.isNotEmpty == true)
                        RenterInfoRow(
                          icon: Icons.sticky_note_2_outlined,
                          label: 'Lý do khấu trừ',
                          value: contract.depositDeductionReason!,
                        ),
                      if (contract.depositRefundAmount != null)
                        RenterInfoRow(
                          icon: Icons.currency_exchange_rounded,
                          label: 'Tiền cọc hoàn trả',
                          value: formatVnd(contract.depositRefundAmount!),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.home_outlined,
                  title: 'Thông tin thuê',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.meeting_room_outlined,
                      label: 'Phòng',
                      value: contract.roomCode,
                    ),
                    RenterInfoRow(
                      icon: Icons.apartment_rounded,
                      label: 'Nhà trọ',
                      value: contract.propertyName,
                    ),
                    RenterInfoRow(
                      icon: Icons.login_rounded,
                      label: 'Ngày vào ở',
                      value: formatDate(contract.moveInDate),
                    ),
                    RenterInfoRow(
                      icon: Icons.event_busy_outlined,
                      label: 'Ngày kết thúc',
                      value: formatDate(contract.endDate),
                    ),
                    RenterInfoRow(
                      icon: Icons.logout_rounded,
                      label: 'Ngày chuyển đi',
                      value: contract.moveOutDate == null
                          ? 'Chưa chuyển đi'
                          : formatDate(contract.moveOutDate!),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.payments_outlined,
                  title: 'Chi phí',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.attach_money_rounded,
                      label: 'Giá thuê',
                      value: '${formatVnd(contract.monthlyRent)}đ/tháng',
                    ),
                    RenterInfoRow(
                      icon: Icons.savings_outlined,
                      label: 'Tiền đặt cọc',
                      value: '${formatVnd(contract.depositAmount)}đ',
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.draw_outlined,
                  title: 'Thông tin ký kết',
                ),
                RenterInfoGroup(
                  rows: [
                    RenterInfoRow(
                      icon: Icons.edit_calendar_outlined,
                      label: 'Ngày ký',
                      value: formatDate(contract.signedAt),
                    ),
                    RenterInfoRow(
                      icon: Icons.badge_outlined,
                      label: 'Người tạo',
                      value: contract.createdByName,
                    ),
                    RenterInfoRow(
                      icon: Icons.schedule_rounded,
                      label: 'Ngày tạo',
                      value: formatDate(contract.createdAt),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const RenterGroupTitle(
                  icon: Icons.sticky_note_2_outlined,
                  title: 'Ghi chú',
                ),
                RoomPanel(
                  child: Text(
                    (contract.note ?? '').trim().isEmpty
                        ? 'Không có ghi chú.'
                        : contract.note!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: palette.secondary),
                  ),
                ),
                if (widget.canTerminate &&
                    !contract.contractEnded &&
                    !contract.archived) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    key: const Key('ownerEditContractButton'),
                    onPressed: _editingContract
                        ? null
                        : () => _editContract(contract),
                    icon: _editingContract
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.edit_outlined),
                    label: Text(
                      _editingContract
                          ? 'Đang cập nhật hợp đồng…'
                          : 'Chỉnh sửa hợp đồng',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (widget.canTerminate && !contract.contractEnded) ...[
                  OutlinedButton.icon(
                    key: const Key('contractTerminationOpenButton'),
                    onPressed: _openingTermination
                        ? null
                        : () => _openTermination(contract),
                    icon: _openingTermination
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.assignment_return_outlined),
                    label: Text(
                      _openingTermination
                          ? 'Đang mở thanh lý…'
                          : 'Thanh lý hợp đồng',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.red,
                      side: BorderSide(color: palette.red),
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.canTerminate &&
                    !contract.archived &&
                    (contract.contractEnded ||
                        !contract.endDate.isAfter(DateTime.now()))) ...[
                  OutlinedButton.icon(
                    key: const Key('ownerDeleteContractButton'),
                    onPressed: _deletingContract
                        ? null
                        : () => _deleteContract(contract),
                    icon: _deletingContract
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline_rounded),
                    label: Text(
                      _deletingContract
                          ? 'Đang kiểm tra hợp đồng…'
                          : 'Xóa hợp đồng',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.red,
                      side: BorderSide(color: palette.red),
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _soon(context, 'Tải hợp đồng'),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Tải hợp đồng'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.text,
                          side: BorderSide(color: palette.blue),
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _soon(context, 'Xem file hợp đồng'),
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Xem file'),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.blue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditContractDialog extends StatefulWidget {
  const _EditContractDialog({required this.contract, required this.onSave});

  final OwnerContract contract;
  final Future<void> Function(ContractTermsDraft draft) onSave;

  @override
  State<_EditContractDialog> createState() => _EditContractDialogState();
}

class _EditContractDialogState extends State<_EditContractDialog> {
  late final TextEditingController _rentController;
  late final TextEditingController _noteController;
  late DateTime _endDate;
  bool _saving = false;
  String? _errorMessage;

  DateTime get _minimumEndDate {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
  }

  @override
  void initState() {
    super.initState();
    _rentController = TextEditingController(
      text: widget.contract.monthlyRent.toString(),
    );
    _noteController = TextEditingController(text: widget.contract.note ?? '');
    _endDate = DateTime(
      widget.contract.endDate.year,
      widget.contract.endDate.month,
      widget.contract.endDate.day,
    );
  }

  @override
  void dispose() {
    _rentController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _chooseEndDate() async {
    if (_saving) return;
    final minimum = _minimumEndDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: _endDate.isAfter(minimum) ? _endDate : minimum,
      firstDate: minimum,
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) setState(() => _endDate = selected);
  }

  Future<void> _save() async {
    if (_saving) return;
    final rent = int.tryParse(_rentController.text.trim());
    if (rent == null || rent < 0) {
      setState(() => _errorMessage = 'Giá thuê không hợp lệ.');
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await widget.onSave(
        ContractTermsDraft(
          contractId: widget.contract.contractId,
          endDate: _endDate,
          monthlyRent: rent,
          note: _noteController.text.trim(),
          expectedEndDate: widget.contract.endDate,
          expectedMonthlyRent: widget.contract.monthlyRent,
          expectedNote: widget.contract.note ?? '',
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = 'Không thể lưu thay đổi: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Chỉnh sửa hợp đồng'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Hợp đồng: ${widget.contract.contractId}'),
            const SizedBox(height: 12),
            TextField(
              controller: _rentController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Giá thuê mỗi tháng (VNĐ)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _chooseEndDate,
              icon: const Icon(Icons.event_outlined),
              label: Text('Ngày kết thúc: ${formatDate(_endDate)}'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLength: 2000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Thay đổi giá thuê chỉ áp dụng cho hóa đơn tạo sau. Hóa đơn đã phát hành được giữ nguyên.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Hủy'),
      ),
      FilledButton(
        key: const Key('ownerSaveContractTermsButton'),
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Lưu thay đổi'),
      ),
    ],
  );
}
