import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/room_records.dart';

class RoomPalette {
  static const _darkBackground = Color(0xFF080F1C);
  static const _darkSurface = Color(0xFF101B2D);
  static const _darkSurfaceRaised = Color(0xFF132239);
  static const _darkBorder = Color(0xFF26364D);
  const RoomPalette({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.blue,
    required this.cyan,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.border,
    required this.green,
    required this.amber,
    required this.red,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color blue;
  final Color cyan;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color border;
  final Color green;
  final Color amber;
  final Color red;

  static RoomPalette of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return RoomPalette(
      background: isDark ? _darkBackground : RentFlowPalette.lightBackground,
      surface: isDark ? _darkSurface : RentFlowPalette.lightPanel,
      surfaceRaised: isDark ? _darkSurfaceRaised : RentFlowPalette.lightInput,
      blue: isDark ? const Color(0xFF2878F0) : const Color(0xFF155FC0),
      cyan: isDark ? const Color(0xFF16C7C2) : const Color(0xFF087D99),
      text: isDark ? Colors.white : RentFlowPalette.lightText,
      secondary: isDark ? const Color(0xFFB3C0D2) : RentFlowPalette.lightMuted,
      muted: isDark ? const Color(0xFF94A3B8) : RentFlowPalette.lightMuted,
      border: isDark ? _darkBorder : RentFlowPalette.lightBorder,
      green: isDark ? const Color(0xFF21D29B) : const Color(0xFF087D5B),
      amber: isDark ? const Color(0xFFFFB547) : const Color(0xFF9A5B00),
      red: isDark ? const Color(0xFFFF6B78) : const Color(0xFFB42336),
    );
  }
}

String formatVnd(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => '.',
);

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String roomStatusLabel(RoomStatus status) => switch (status) {
  RoomStatus.occupied => 'Đang thuê',
  RoomStatus.vacant => 'Trống',
  RoomStatus.maintenance => 'Bảo trì',
};

class RoomPhoto extends StatelessWidget {
  const RoomPhoto({
    required this.asset,
    required this.width,
    required this.height,
    this.borderRadius = 14,
    super.key,
  });

  final String asset;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        asset,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => SizedBox(
          width: width,
          height: height,
          child: Builder(
            builder: (context) {
              final palette = RoomPalette.of(context);
              return ColoredBox(
                color: palette.surfaceRaised,
                child: Icon(
                  Icons.bedroom_parent_outlined,
                  color: palette.muted,
                  size: 32,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class RoomStatusBadge extends StatelessWidget {
  const RoomStatusBadge({required this.status, super.key});

  final RoomStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    final color = switch (status) {
      RoomStatus.occupied => palette.green,
      RoomStatus.vacant => palette.amber,
      RoomStatus.maintenance => palette.blue,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        roomStatusLabel(status),
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class RoomPanel extends StatelessWidget {
  const RoomPanel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }
}

class RoomSectionTitle extends StatelessWidget {
  const RoomSectionTitle(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = RoomPalette.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: palette.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
