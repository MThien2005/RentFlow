import 'package:flutter/material.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../contract/presentation/widgets/tenant_contract_card.dart';
import '../../../dashboard/presentation/widgets/tenant_bottom_nav.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_bill_invoice.dart';
import '../widgets/tenant_bill_widgets.dart';

class TenantBillDetailPage extends StatelessWidget {
  const TenantBillDetailPage({required this.invoice, super.key});

  final TenantBillInvoice invoice;

  static IconData _icon(TenantBillLineKind kind) => switch (kind) {
    TenantBillLineKind.rent => Icons.home_outlined,
    TenantBillLineKind.electricity => Icons.bolt_outlined,
    TenantBillLineKind.water => Icons.water_drop_outlined,
    TenantBillLineKind.service => Icons.cleaning_services_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unpaid = invoice.status == TenantBillStatus.unpaid;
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
          'Chi tiết hóa đơn',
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
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 10,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Hóa đơn tháng ${billPeriodLabel(invoice.period)}',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    'Mã HD: ${invoice.code}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              TenantBillStatusBadge(status: invoice.status),
                            ],
                          ),
                        ),
                        _Section(
                          icon: Icons.info_outline_rounded,
                          title: 'Thông tin chung',
                          children: [
                            _Line(label: 'Phòng', value: invoice.roomCode),
                            _Line(
                              label: 'Nhà trọ',
                              value: invoice.propertyName,
                            ),
                            _Line(
                              label: 'Kỳ thanh toán',
                              value: 'Tháng ${billPeriodLabel(invoice.period)}',
                            ),
                            _Line(
                              label: 'Ngày tạo',
                              value: formatDate(invoice.createdAt),
                            ),
                          ],
                        ),
                        _Section(
                          icon: Icons.layers_outlined,
                          title: 'Chi tiết thanh toán',
                          children: [
                            for (final line in invoice.lines)
                              _Line(
                                icon: _icon(line.kind),
                                label: line.label,
                                subtitle: line.detail,
                                value: formatVnd(line.amount),
                              ),
                            const SizedBox(height: 6),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                child: _Line(
                                  label: 'Tổng thanh toán',
                                  value: formatVnd(invoice.total),
                                  strong: true,
                                  padding: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                        _Section(
                          icon: Icons.check_circle_outline_rounded,
                          title: 'Trạng thái thanh toán',
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Trạng thái',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  TenantBillStatusBadge(status: invoice.status),
                                ],
                              ),
                            ),
                            _Line(
                              label: 'Hạn thanh toán',
                              value: formatDate(invoice.dueDate),
                            ),
                          ],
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (unpaid) ...[
                        TenantGradientButton(
                          label: 'Thanh toán ngay',
                          icon: Icons.credit_card_rounded,
                          onPressed: () =>
                              showTenantPlaceholder(context, 'Thanh toán'),
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              showTenantPlaceholder(context, 'Tải hóa đơn'),
                          icon: const Icon(Icons.file_download_outlined),
                          label: const Text('Tải hóa đơn (PDF)'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 52),
                            foregroundColor: colors.primary,
                            side: BorderSide(color: colors.outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TenantPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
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
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.value,
    this.icon,
    this.subtitle,
    this.strong = false,
    this.padding = 7,
  });
  final String label;
  final String value;
  final IconData? icon;
  final String? subtitle;
  final bool strong;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: padding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: colors.onSurfaceVariant),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: icon != null || strong
                        ? FontWeight.w800
                        : FontWeight.w400,
                    color: icon != null || strong
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: strong ? 17 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
