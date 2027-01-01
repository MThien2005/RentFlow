import 'package:flutter/material.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../dashboard/presentation/widgets/tenant_dashboard_cards.dart';
import '../../domain/entities/tenant_active_contract.dart';

class TenantContractDetailCard extends StatelessWidget {
  const TenantContractDetailCard({
    required this.contract,
    required this.onViewDetail,
    required this.onDownload,
    super.key,
  });

  final TenantActiveContract contract;
  final VoidCallback onViewDetail;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final positive = dark ? const Color(0xFF2EE59D) : const Color(0xFF087D5B);
    final paid = contract.paymentStatus == TenantPaymentStatus.paid;
    final unavailable =
        contract.paymentStatus == TenantPaymentStatus.unavailable;
    return TenantPanel(
      highlight: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: colors.primary.withValues(alpha: .14),
                    child: Icon(
                      Icons.description_outlined,
                      color: colors.primary,
                    ),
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
                ],
              );
              final badge = _Badge(
                label: contract.contractStatus == TenantContractStatus.active
                    ? 'Đang hiệu lực'
                    : 'Đã kết thúc',
                color: contract.contractStatus == TenantContractStatus.active
                    ? positive
                    : colors.onSurfaceVariant,
              );
              if (constraints.maxWidth < 330) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 10), badge],
                );
              }
              return Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 8),
                  badge,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 300;
              final image = ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  contract.photoAsset,
                  width: narrow ? double.infinity : 124,
                  height: 104,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => SizedBox(
                    width: 124,
                    height: 104,
                    child: ColoredBox(
                      color: colors.surfaceContainerHighest,
                      child: const Icon(Icons.bed_outlined),
                    ),
                  ),
                ),
              );
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _IconLine(
                    icon: Icons.bed_outlined,
                    text: 'Phòng ${contract.roomCode}',
                    strong: true,
                  ),
                  const SizedBox(height: 8),
                  _IconLine(
                    icon: Icons.apartment_outlined,
                    text: contract.propertyName,
                  ),
                  const SizedBox(height: 8),
                  _IconLine(
                    icon: Icons.location_on_outlined,
                    text: contract.address,
                  ),
                ],
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [image, const SizedBox(height: 12), info],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  image,
                  const SizedBox(width: 14),
                  Expanded(child: info),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: colors.outlineVariant),
          _InfoRow(
            icon: Icons.calendar_month_outlined,
            label: 'Thời gian thuê',
            value:
                '${formatDate(contract.moveInDate)} – ${formatDate(contract.endDate)}',
          ),
          Divider(height: 1, color: colors.outlineVariant),
          _InfoRow(
            icon: Icons.payments_outlined,
            label: 'Giá thuê',
            value: '${formatVnd(contract.monthlyRent)} / tháng',
          ),
          Divider(height: 1, color: colors.outlineVariant),
          _InfoRow(
            icon: Icons.shield_outlined,
            label: 'Đặt cọc',
            value: formatVnd(contract.depositAmount),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          _InfoRow(
            icon: Icons.description_outlined,
            label: 'Trạng thái thanh toán',
            value: unavailable
                ? 'Chưa có dữ liệu'
                : paid
                ? 'Đã thanh toán'
                : 'Chờ thanh toán',
            valueColor: unavailable
                ? colors.onSurfaceVariant
                : paid
                ? positive
                : colors.error,
            valueIcon: unavailable
                ? null
                : paid
                ? Icons.check_circle_rounded
                : Icons.schedule_rounded,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked =
                  constraints.maxWidth < 320 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.2;
              final view = OutlinedButton.icon(
                onPressed: onViewDetail,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Xem chi tiết'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.onSurface,
                  minimumSize: const Size(0, 52),
                  side: BorderSide(color: colors.outline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              );
              final download = TenantGradientButton(
                label: 'Tải hợp đồng',
                icon: Icons.file_download_outlined,
                onPressed: onDownload,
              );
              if (stacked) {
                return Column(
                  children: [
                    SizedBox(width: double.infinity, child: view),
                    const SizedBox(height: 10),
                    download,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: view),
                  const SizedBox(width: 12),
                  Expanded(child: download),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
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
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _IconLine extends StatelessWidget {
  const _IconLine({
    required this.icon,
    required this.text,
    this.strong = false,
  });
  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: strong
                ? theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  )
                : theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.valueIcon,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final IconData? valueIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (valueIcon != null) ...[
                  Icon(valueIcon, size: 20, color: valueColor),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: valueColor ?? colors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TenantGradientButton extends StatelessWidget {
  const TenantGradientButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 52,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(colors: [primary, const Color(0xFF16C7C2)]),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: loading ? null : onPressed,
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
