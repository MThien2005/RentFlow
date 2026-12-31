import '../../domain/entities/room_utility_billing_config.dart';

class RoomUtilityBillingConfigModel {
  const RoomUtilityBillingConfigModel._();

  static RoomUtilityBillingConfig fromMap(Map<String, dynamic> data) {
    final electricity = switch (data['electricity_billing_mode']) {
      null || 'BY_KWH' => ElectricityBillingMode.byKwh,
      'FIXED_PER_ROOM' => ElectricityBillingMode.fixedPerRoom,
      _ => throw const FormatException('Cấu hình tính tiền điện không hợp lệ.'),
    };
    final water = switch (data['water_billing_mode']) {
      null || 'BY_M3' => WaterBillingMode.byM3,
      'BY_PERSON' => WaterBillingMode.byPerson,
      'FIXED_PER_ROOM' => WaterBillingMode.fixedPerRoom,
      _ => throw const FormatException('Cấu hình tính tiền nước không hợp lệ.'),
    };
    return RoomUtilityBillingConfig(electricity: electricity, water: water);
  }

  static Map<String, Object?> toMap(RoomUtilityBillingConfig config) => {
    'electricity_billing_mode': switch (config.electricity) {
      ElectricityBillingMode.byKwh => 'BY_KWH',
      ElectricityBillingMode.fixedPerRoom => 'FIXED_PER_ROOM',
    },
    'water_billing_mode': switch (config.water) {
      WaterBillingMode.byM3 => 'BY_M3',
      WaterBillingMode.byPerson => 'BY_PERSON',
      WaterBillingMode.fixedPerRoom => 'FIXED_PER_ROOM',
    },
  };
}
