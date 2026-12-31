import 'package:flutter/material.dart';

import '../../domain/entities/tenant_maintenance.dart';

extension MaintenanceStatusUi on MaintenanceStatus {
  String get label => switch (this) {
    MaintenanceStatus.pending => 'Chờ tiếp nhận',
    MaintenanceStatus.processing => 'Đang xử lý',
    MaintenanceStatus.completed => 'Đã hoàn thành',
    MaintenanceStatus.rejected => 'Đã từ chối',
    MaintenanceStatus.cancelled => 'Đã hủy',
  };

  Color color(bool dark) => switch (this) {
    MaintenanceStatus.pending || MaintenanceStatus.processing =>
      dark ? const Color(0xFFFFB84D) : const Color(0xFFB26A00),
    MaintenanceStatus.completed =>
      dark ? const Color(0xFF2EE59D) : const Color(0xFF087D5B),
    MaintenanceStatus.rejected =>
      dark ? const Color(0xFFFF6B6B) : const Color(0xFFC62828),
    MaintenanceStatus.cancelled =>
      dark ? const Color(0xFF9CA3AF) : const Color(0xFF596273),
  };
}

class MaintenanceStatusBadge extends StatelessWidget {
  const MaintenanceStatusBadge({required this.status, super.key});

  final MaintenanceStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = status.color(theme.brightness == Brightness.dark);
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
              status.label,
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
