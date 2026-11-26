import 'package:flutter/material.dart';

import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../bill/presentation/widgets/owner_bill_widgets.dart';
import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/revenue_report.dart';

class RevenueBarChart extends StatelessWidget {
  const RevenueBarChart({required this.points, super.key});

  final List<RevenueMonthPoint> points;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    final peak = points.fold(0, (m, p) => p.amount > m ? p.amount : m);
    return SizedBox(
      height: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final point in points)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (points.length <= 4)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatVnd(point.amount),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.secondary,
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Flexible(
                      child: FractionallySizedBox(
                        heightFactor: peak == 0
                            ? .02
                            : (point.amount / peak).clamp(.02, 1.0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [palette.cyan, palette.blue],
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8),
                            ),
                          ),
                          child: const SizedBox(width: double.infinity),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'T${point.month.month}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RevenueShareRow extends StatelessWidget {
  const RevenueShareRow({
    required this.label,
    required this.amount,
    required this.total,
    required this.color,
    super.key,
  });

  final String label;
  final int amount;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    final share = total == 0 ? 0.0 : amount / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatVnd(amount)}đ · ${(share * 100).round()}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              color: color,
              backgroundColor: palette.border,
            ),
          ),
        ],
      ),
    );
  }
}

String revenueSourceLabel(OwnerFeeType type) => ownerFeeTypeLabel(type);
