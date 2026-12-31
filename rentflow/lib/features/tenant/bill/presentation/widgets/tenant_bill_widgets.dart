import 'package:flutter/material.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_bill_invoice.dart';

String billPeriodLabel(DateTime period) =>
    '${period.month.toString().padLeft(2, '0')}/${period.year}';

class TenantBillStatusBadge extends StatelessWidget {
  const TenantBillStatusBadge({required this.status, super.key});

  final TenantBillStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final paid = status == TenantBillStatus.paid;
    final color = paid
        ? (dark ? const Color(0xFF2EE59D) : const Color(0xFF087D5B))
        : status == TenantBillStatus.partiallyPaid
        ? (dark ? const Color(0xFFFFC94A) : const Color(0xFF9A6A00))
        : (dark ? const Color(0xFFFF6B6B) : const Color(0xFFC62828));
    final label = switch (status) {
      TenantBillStatus.paid => 'Đã thanh toán',
      TenantBillStatus.partiallyPaid => 'Đã thanh toán một phần',
      TenantBillStatus.unpaid => 'Chưa thanh toán',
      TenantBillStatus.overdue => 'Quá hạn',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TenantBillFilterChip extends StatelessWidget {
  const TenantBillFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Colors.transparent : colors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? Colors.transparent : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: selected
              ? BoxDecoration(
                  gradient: LinearGradient(
                    colors: [const Color(0xFF16A5F0), colors.primary],
                  ),
                )
              : null,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected ? Colors.white : colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TenantBillTile extends StatelessWidget {
  const TenantBillTile({required this.invoice, required this.onTap, super.key});

  final TenantBillInvoice invoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: TenantPanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inline = constraints.maxWidth >= 330;
            final info = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hóa đơn tháng ${billPeriodLabel(invoice.period)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatVnd(invoice.total),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!inline) ...[
                  const SizedBox(height: 6),
                  TenantBillStatusBadge(status: invoice.status),
                ],
              ],
            );
            return Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: colors.primary.withValues(alpha: .14),
                  child: Icon(
                    Icons.description_outlined,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: info),
                if (inline) ...[
                  const SizedBox(width: 8),
                  TenantBillStatusBadge(status: invoice.status),
                ],
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
