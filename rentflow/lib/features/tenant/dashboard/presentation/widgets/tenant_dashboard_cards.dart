import 'package:flutter/material.dart';

import '../../domain/entities/tenant_dashboard.dart';

class TenantPanel extends StatelessWidget {
  const TenantPanel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.highlight = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: highlight
              ? colors.primary.withValues(alpha: .6)
              : colors.outlineVariant,
        ),
      ),
      child: child,
    );
  }
}

class TenantRoomCard extends StatelessWidget {
  const TenantRoomCard({
    required this.dashboard,
    required this.onTap,
    super.key,
  });
  final TenantDashboard dashboard;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: TenantPanel(
        highlight: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.home_rounded, color: colors.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Phòng đang thuê',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF087D5B).withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dark
                              ? const Color(0xFF2EE59D)
                              : const Color(0xFF087D5B),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Đang thuê',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: dark
                              ? const Color(0xFF71E0B8)
                              : const Color(0xFF087D5B),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 280;
                final photoAsset = dashboard.room.photoAsset;
                final image = ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: photoAsset != null && photoAsset.isNotEmpty
                      ? Image.asset(
                          photoAsset,
                          width: narrow ? double.infinity : 108,
                          height: 92,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => SizedBox(
                            width: 108,
                            height: 92,
                            child: ColoredBox(
                              color: colors.surfaceContainerHighest,
                              child: const Icon(Icons.bed_outlined),
                            ),
                          ),
                        )
                      : SizedBox(
                          width: narrow ? double.infinity : 108,
                          height: 92,
                          child: ColoredBox(
                            color: colors.surfaceContainerHighest,
                            child: Icon(
                              Icons.bed_outlined,
                              size: 34,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                );
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dashboard.room.number?.isNotEmpty == true
                          ? 'Phòng ${dashboard.room.number}'
                          : 'Phòng đang thuê',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _DetailLine(
                      icon: Icons.apartment_outlined,
                      text: dashboard.property.name ?? 'Nhà trọ trong hợp đồng',
                    ),
                    const SizedBox(height: 5),
                    _DetailLine(
                      icon: Icons.location_on_outlined,
                      text:
                          dashboard.property.address ??
                          'Địa chỉ chưa được chia sẻ',
                    ),
                  ],
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [image, const SizedBox(height: 10), details],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    image,
                    const SizedBox(width: 14),
                    Expanded(child: details),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class TenantContractCard extends StatelessWidget {
  const TenantContractCard({
    required this.contract,
    required this.onDetail,
    super.key,
  });
  final TenantContract contract;
  final VoidCallback onDetail;

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final button = OutlinedButton.icon(
      onPressed: onDetail,
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.chevron_right_rounded),
      label: const Text('Xem chi tiết'),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.primary, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        minimumSize: const Size(0, 48),
      ),
    );
    return TenantPanel(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '#${contract.code}',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              _DetailLine(
                icon: Icons.calendar_month_outlined,
                text:
                    '${_date(contract.startDate)} – ${_date(contract.endDate)}',
              ),
            ],
          );
          final wide =
              constraints.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.15;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.description_outlined,
                    color: colors.onSurfaceVariant,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Hợp đồng hiện tại',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (wide)
                Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: 8),
                    button,
                  ],
                )
              else ...[
                info,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: button),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        icon,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 5),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}

class TenantInvoiceCard extends StatelessWidget {
  const TenantInvoiceCard({
    required this.invoice,
    required this.onPay,
    super.key,
  });
  final TenantInvoice invoice;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final period =
        '${invoice.period.month.toString().padLeft(2, '0')}/${invoice.period.year}';
    final due =
        '${invoice.dueDate.day.toString().padLeft(2, '0')}/${invoice.dueDate.month.toString().padLeft(2, '0')}/${invoice.dueDate.year}';
    final amount = invoice.amount.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return TenantPanel(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: theme.colorScheme.primary.withValues(
                  alpha: .12,
                ),
                child: Icon(
                  Icons.receipt_long_outlined,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hóa đơn tháng $period',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$amount đ',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Hạn thanh toán: $due',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final button = FilledButton(
            onPressed: onPay,
            child: const Text('Thanh toán'),
          );
          if (constraints.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.15) {
            return Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 8),
                button,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              details,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: button),
            ],
          );
        },
      ),
    );
  }
}
