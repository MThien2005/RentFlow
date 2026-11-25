import 'package:flutter/material.dart';

import '../../domain/entities/service_records.dart';

class ServiceStatusBadge extends StatelessWidget {
  const ServiceStatusBadge({required this.status, super.key});

  final ServiceStatus status;

  @override
  Widget build(BuildContext context) {
    final isActive = status == ServiceStatus.active;
    final color = isActive ? const Color(0xFF18A989) : const Color(0xFF8292A8);
    final textColor = isActive
        ? (Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF8AF0D5)
              : const Color(0xFF08715F))
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }
}
