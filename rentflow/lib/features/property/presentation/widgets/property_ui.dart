import 'package:flutter/material.dart';

import '../../../room/domain/entities/room_records.dart';
import '../../../room/presentation/widgets/room_ui.dart';

class PropertyPhoto extends StatelessWidget {
  const PropertyPhoto({
    required this.asset,
    required this.width,
    required this.height,
    this.borderRadius = 14,
    this.fit = BoxFit.cover,
    super.key,
  });

  final String asset;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    Widget placeholder(
      BuildContext context,
      Object error,
      StackTrace? stackTrace,
    ) => SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: RoomPalette.of(context).surfaceRaised,
        child: Icon(
          Icons.apartment_rounded,
          color: RoomPalette.of(context).muted,
          size: 32,
        ),
      ),
    );
    final uri = Uri.tryParse(asset);
    final isNetwork =
        uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || uri.scheme == 'http');
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: isNetwork
          ? Image.network(
              asset,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: placeholder,
            )
          : Image.asset(
              asset,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: placeholder,
            ),
    );
  }
}

class PropertyStatusBadge extends StatelessWidget {
  const PropertyStatusBadge({required this.status, super.key});

  final PropertyStatus status;

  @override
  Widget build(BuildContext context) {
    final active = status == PropertyStatus.active;
    final color = active
        ? RoomPalette.of(context).green
        : RoomPalette.of(context).amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        active ? 'Đang hoạt động' : 'Ngừng hoạt động',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class PropertyMetricTile extends StatelessWidget {
  const PropertyMetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    super.key,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 88),
      padding: const EdgeInsets.fromLTRB(5, 10, 5, 9),
      decoration: BoxDecoration(
        color: RoomPalette.of(context).surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: RoomPalette.of(context).border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 5),
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: RoomPalette.of(context).text,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: RoomPalette.of(context).secondary,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class PropertyDetailLine extends StatelessWidget {
  const PropertyDetailLine({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 35),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: RoomPalette.of(context).border)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: RoomPalette.of(context).secondary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: RoomPalette.of(context).secondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: RoomPalette.of(context).text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
