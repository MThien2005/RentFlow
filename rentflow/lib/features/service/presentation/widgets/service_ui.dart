import 'package:flutter/material.dart';

import '../../domain/entities/service_records.dart';

abstract final class ServiceVisuals {
  static const teal = Color(0xFF16C7C2);

  static IconData iconForName(String name) {
    final value = name.toLowerCase();
    if (value.contains('điện')) return Icons.bolt_rounded;
    if (value.contains('nước')) return Icons.water_drop_outlined;
    if (value.contains('internet') || value.contains('wifi')) {
      return Icons.wifi_rounded;
    }
    if (value.contains('vệ sinh') || value.contains('dọn')) {
      return Icons.cleaning_services_outlined;
    }
    return Icons.tune_rounded;
  }

  static Color colorForName(String name) {
    final value = name.toLowerCase();
    if (value.contains('điện')) return const Color(0xFFF4BE42);
    if (value.contains('nước')) return const Color(0xFF36A8FF);
    if (value.contains('internet') || value.contains('wifi')) {
      return const Color(0xFFCE82F3);
    }
    if (value.contains('vệ sinh') || value.contains('dọn')) {
      return const Color(0xFFE982D4);
    }
    return const Color(0xFF55A7FF);
  }
}

String formatServicePrice(int value) {
  final digits = value.toString();
  final groups = <String>[];
  for (var end = digits.length; end > 0; end -= 3) {
    final start = end - 3 < 0 ? 0 : end - 3;
    groups.insert(0, digits.substring(start, end));
  }
  return groups.join('.');
}

String servicePriceLabel(ServiceItem service) =>
    '${formatServicePrice(service.priceVnd)} đ/${service.unit}';

int serviceAppliedRoomCount(
  ServiceItem service,
  List<ServicePropertyOption> properties,
) {
  final activeRoomCount = service.activeRoomCount;
  if (activeRoomCount != null) return activeRoomCount;
  return switch (service.scopeType) {
    ServiceScopeType.entireSystem => properties.fold(
      0,
      (total, property) => total + property.roomCount,
    ),
    ServiceScopeType.selectedProperties =>
      properties
          .where((property) => service.propertyIds.contains(property.id))
          .fold(0, (total, property) => total + property.roomCount),
    ServiceScopeType.selectedRooms => service.roomIds.length,
  };
}
