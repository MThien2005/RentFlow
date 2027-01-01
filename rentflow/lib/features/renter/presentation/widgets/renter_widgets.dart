import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/renter_records.dart';

String renterStatusLabel(RenterStatus status) => switch (status) {
  RenterStatus.renting => 'Đang thuê',
  RenterStatus.expiring => 'Sắp hết hạn',
  RenterStatus.left => 'Đã rời đi',
  RenterStatus.archived => 'Đã lưu trữ',
  RenterStatus.unknown => 'Chưa cập nhật',
};

Color renterStatusColor(RoomPalette palette, RenterStatus status) =>
    switch (status) {
      RenterStatus.renting => palette.green,
      RenterStatus.expiring => palette.amber,
      RenterStatus.left => palette.red,
      RenterStatus.archived => palette.muted,
      RenterStatus.unknown => palette.muted,
    };

String renterGenderLabel(RenterGender? gender) => switch (gender) {
  RenterGender.male => 'Nam',
  RenterGender.female => 'Nữ',
  null => 'Chưa cập nhật',
};

void showRenterPlaceholder(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature đang được xây dựng.')));
}

class RenterAvatar extends StatelessWidget {
  const RenterAvatar({required this.name, this.size = 48, super.key});

  final String name;
  final double size;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final first = parts.first.characters.first;
    return parts.length == 1
        ? first.toUpperCase()
        : (first + parts.last.characters.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.blue.withValues(alpha: .14),
        border: Border.all(color: palette.blue.withValues(alpha: .55)),
      ),
      child: Text(
        _initials,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: palette.blue,
          fontSize: size * .34,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class RenterStatusBadge extends StatelessWidget {
  const RenterStatusBadge({required this.status, super.key});

  final RenterStatus status;

  @override
  Widget build(BuildContext context) {
    final color = renterStatusColor(RoomPalette.of(context), status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Text(
        renterStatusLabel(status),
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class RenterGroupTitle extends StatelessWidget {
  const RenterGroupTitle({required this.icon, required this.title, super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: palette.blue, size: 22),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: palette.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RenterInfoRow {
  const RenterInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.suffix,
    this.suffixColor,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final String? suffix;
  final Color? suffixColor;
  final VoidCallback? onTap;
}

class RenterInfoGroup extends StatelessWidget {
  const RenterInfoGroup({required this.rows, super.key});

  final List<RenterInfoRow> rows;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final theme = Theme.of(context);
    return RoomPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: palette.border),
            InkWell(
              onTap: rows[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  children: [
                    Icon(rows[i].icon, color: palette.muted, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      rows[i].label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.secondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: rows[i].value,
                          children: [
                            if (rows[i].suffix != null)
                              TextSpan(
                                text: ' ${rows[i].suffix}',
                                style: TextStyle(
                                  color: rows[i].suffixColor ?? palette.green,
                                ),
                              ),
                          ],
                        ),
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: rows[i].valueColor ?? palette.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class RenterMessage extends StatelessWidget {
  const RenterMessage({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: palette.muted, size: 44),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: palette.secondary),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
