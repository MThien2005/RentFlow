import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/entities/tenant_maintenance.dart';

extension MaintenanceIssueTypeUi on MaintenanceIssueType {
  String get label => switch (this) {
    MaintenanceIssueType.water => 'Nước',
    MaintenanceIssueType.electricity => 'Điện',
    MaintenanceIssueType.airConditioner => 'Điều hòa',
    MaintenanceIssueType.doorLock => 'Cửa, khóa',
    MaintenanceIssueType.internet => 'Internet',
    MaintenanceIssueType.other => 'Khác',
  };

  IconData get icon => switch (this) {
    MaintenanceIssueType.water => Icons.water_drop_outlined,
    MaintenanceIssueType.electricity => Icons.bolt_outlined,
    MaintenanceIssueType.airConditioner => Icons.ac_unit_rounded,
    MaintenanceIssueType.doorLock => Icons.meeting_room_outlined,
    MaintenanceIssueType.internet => Icons.wifi_rounded,
    MaintenanceIssueType.other => Icons.apps_rounded,
  };
}

class MaintenanceFieldLabel extends StatelessWidget {
  const MaintenanceFieldLabel({
    required this.icon,
    required this.text,
    this.required = false,
    this.hint,
    super.key,
  });

  final IconData icon;
  final String text;
  final bool required;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 22),
        const SizedBox(width: 10),
        Flexible(
          child: Text.rich(
            TextSpan(
              text: text,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              children: [
                if (required)
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: colors.error),
                  ),
                if (hint != null)
                  TextSpan(
                    text: ' $hint',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class MaintenanceIssueOption extends StatelessWidget {
  const MaintenanceIssueOption({
    required this.type,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final MaintenanceIssueType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: type.label,
      child: Material(
        color: selected
            ? colors.primary.withValues(alpha: .14)
            : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                Icon(type.icon, color: selected ? colors.primary : null),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    type.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle, size: 22, color: colors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MaintenanceImageTile extends StatelessWidget {
  const MaintenanceImageTile({
    required this.path,
    required this.onRemove,
    super.key,
  });

  final String path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                cacheWidth: 300,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: colors.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: Semantics(
              button: true,
              label: 'Xóa ảnh',
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.scrim.withValues(alpha: .75),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MaintenanceAddImageTile extends StatelessWidget {
  const MaintenanceAddImageTile({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedBorderPainter(colors.primary.withValues(alpha: .7)),
        child: SizedBox(
          width: 96,
          height: 96,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_rounded, size: 30, color: colors.primary),
              Text(
                'Thêm ảnh',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
