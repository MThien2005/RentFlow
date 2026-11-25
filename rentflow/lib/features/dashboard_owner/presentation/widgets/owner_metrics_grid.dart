import 'package:flutter/material.dart';

import '../../domain/entities/owner_dashboard_snapshot.dart';

class OwnerMetricsGrid extends StatelessWidget {
  const OwnerMetricsGrid({required this.snapshot, super.key});

  final OwnerDashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _MetricData(
        'Nhà trọ',
        snapshot.propertyCount,
        Icons.apartment_rounded,
        const Color(0xFF927AFF),
      ),
      _MetricData(
        'Tổng phòng',
        snapshot.roomCount,
        Icons.bed_rounded,
        const Color(0xFF3687FF),
      ),
      _MetricData(
        'Đang thuê',
        snapshot.occupiedRoomCount,
        Icons.groups_rounded,
        const Color(0xFF22C8A5),
      ),
      _MetricData(
        'Phòng trống',
        snapshot.vacantRoomCount,
        Icons.bed_outlined,
        const Color(0xFFF1A341),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        return GridView.builder(
          itemCount: metrics.length,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: compact ? 2 : 4,
            crossAxisSpacing: 9,
            mainAxisSpacing: 9,
            mainAxisExtent: compact ? 130 : 136,
          ),
          itemBuilder: (context, index) => _MetricCard(data: metrics[index]),
        );
      },
    );
  }
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon, this.color);

  final String label;
  final int value;
  final IconData icon;
  final Color color;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});

  final _MetricData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: data.color.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(data.icon, color: data.color, size: 23),
          ),
          const SizedBox(height: 7),
          Text(
            '${data.value}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            data.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}
