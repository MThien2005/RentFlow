import 'package:flutter/material.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_active_contract.dart';
import '../widgets/tenant_contract_card.dart';

class TenantContractDetailPage extends StatelessWidget {
  const TenantContractDetailPage({required this.contract, super.key});

  final TenantActiveContract contract;

  String get _statusLabel => switch (contract.contractStatus) {
    TenantContractStatus.active => 'Đang hiệu lực',
    TenantContractStatus.ended => 'Đã kết thúc',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final positive = theme.brightness == Brightness.dark
        ? const Color(0xFF2EE59D)
        : const Color(0xFF087D5B);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Chi tiết hợp đồng',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TenantPanel(
                          highlight: true,
                          child: Row(
                            children: [
                              Icon(
                                Icons.description_outlined,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Hợp đồng #${contract.code}',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: positive.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    _statusLabel,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: positive,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _Section(
                          icon: Icons.info_outline_rounded,
                          title: 'Thông tin hợp đồng',
                          rows: [
                            _Row(
                              Icons.person_outline_rounded,
                              'Người đại diện thuê',
                              contract.representativeTenantName,
                            ),
                            _Row(
                              Icons.description_outlined,
                              'Trạng thái hợp đồng',
                              _statusLabel,
                            ),
                          ],
                        ),
                        _Section(
                          icon: Icons.home_rounded,
                          title: 'Thông tin thuê',
                          rows: [
                            _Row(
                              Icons.meeting_room_outlined,
                              'Phòng',
                              contract.roomCode,
                            ),
                            _Row(
                              Icons.calendar_month_outlined,
                              'Ngày bắt đầu thuê',
                              formatDate(contract.moveInDate),
                            ),
                            _Row(
                              Icons.event_available_outlined,
                              'Ngày kết thúc thuê',
                              formatDate(contract.endDate),
                            ),
                            _Row(
                              Icons.logout_rounded,
                              'Ngày chuyển đi',
                              contract.moveOutDate == null
                                  ? 'Chưa chuyển đi'
                                  : formatDate(contract.moveOutDate!),
                              italic: contract.moveOutDate == null,
                            ),
                          ],
                        ),
                        _Section(
                          icon: Icons.layers_outlined,
                          title: 'Chi phí',
                          rows: [
                            _Row(
                              Icons.payments_outlined,
                              'Giá thuê hàng tháng',
                              formatVnd(contract.monthlyRent),
                            ),
                            _Row(
                              Icons.savings_outlined,
                              'Tiền đặt cọc',
                              formatVnd(contract.depositAmount),
                            ),
                          ],
                        ),
                        if (contract.contractStatus ==
                                TenantContractStatus.ended &&
                            contract.moveOutDate != null)
                          _Section(
                            icon: Icons.assignment_turned_in_outlined,
                            title: 'Thanh lý và quyết toán',
                            rows: [
                              _Row(
                                Icons.event_available_outlined,
                                'Ngày chuyển đi thực tế',
                                formatDate(contract.moveOutDate!),
                              ),
                              if (contract.terminationReason != null &&
                                  contract.terminationReason!.isNotEmpty)
                                _Row(
                                  Icons.info_outline_rounded,
                                  'Lý do thanh lý',
                                  contract.terminationReason!,
                                ),
                              if (contract.depositReceivedAmount != null)
                                _Row(
                                  Icons.savings_outlined,
                                  'Cọc thực tế đã nhận',
                                  formatVnd(contract.depositReceivedAmount!),
                                ),
                              if (contract.depositDeductionAmount != null)
                                _Row(
                                  Icons.remove_circle_outline_rounded,
                                  'Khoản khấu trừ',
                                  formatVnd(contract.depositDeductionAmount!),
                                ),
                              if (contract.depositDeductionReason != null &&
                                  contract.depositDeductionReason!.isNotEmpty)
                                _Row(
                                  Icons.notes_rounded,
                                  'Lý do khấu trừ',
                                  contract.depositDeductionReason!,
                                ),
                              if (contract.depositRefundAmount != null)
                                _Row(
                                  Icons.account_balance_wallet_outlined,
                                  'Tiền hoàn trả',
                                  formatVnd(contract.depositRefundAmount!),
                                ),
                              if (contract.terminatedAt != null)
                                _Row(
                                  Icons.schedule_rounded,
                                  'Thời điểm xác nhận',
                                  formatDate(contract.terminatedAt!),
                                ),
                            ],
                            footer:
                                contract.settlementNote == null ||
                                    contract.settlementNote!.isEmpty
                                ? null
                                : Text(
                                    contract.settlementNote!,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                          ),
                        _Section(
                          icon: Icons.edit_outlined,
                          title: 'Thông tin ký kết',
                          rows: [
                            _Row(
                              Icons.event_note_outlined,
                              'Ngày ký hợp đồng',
                              formatDate(contract.signedAt),
                            ),
                            _Row(
                              Icons.person_outline_rounded,
                              'Người tạo hợp đồng',
                              contract.createdByName,
                            ),
                            _Row(
                              Icons.event_outlined,
                              'Ngày tạo',
                              formatDate(contract.createdAt),
                            ),
                          ],
                        ),
                        if (contract.note != null && contract.note!.isNotEmpty)
                          _Section(
                            icon: Icons.sticky_note_2_outlined,
                            title: 'Ghi chú',
                            rows: const [],
                            footer: Text(
                              contract.note!,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: TenantGradientButton(
                    label: 'Tải hợp đồng',
                    icon: Icons.file_download_outlined,
                    onPressed: () =>
                        showTenantPlaceholder(context, 'Tải hợp đồng'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row {
  const _Row(this.icon, this.label, this.value, {this.italic = false});
  final IconData icon;
  final String label;
  final String value;
  final bool italic;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.rows,
    this.footer,
  });
  final IconData icon;
  final String title;
  final List<_Row> rows;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TenantPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: colors.primary, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(row.icon, size: 20, color: colors.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: Text(
                        row.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: Text(
                        row.value,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: row.italic
                              ? FontWeight.w500
                              : FontWeight.w800,
                          fontStyle: row.italic
                              ? FontStyle.italic
                              : FontStyle.normal,
                          color: row.italic ? colors.primary : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ?footer,
          ],
        ),
      ),
    );
  }
}
