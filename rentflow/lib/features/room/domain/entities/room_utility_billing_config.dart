enum ElectricityBillingMode { byKwh, fixedPerRoom }

enum WaterBillingMode { byM3, byPerson, fixedPerRoom }

class RoomUtilityBillingConfig {
  const RoomUtilityBillingConfig({
    this.electricity = ElectricityBillingMode.byKwh,
    this.water = WaterBillingMode.byM3,
  });

  final ElectricityBillingMode electricity;
  final WaterBillingMode water;

  String get electricityLabel => switch (electricity) {
    ElectricityBillingMode.byKwh => 'Theo chỉ số kWh',
    ElectricityBillingMode.fixedPerRoom => 'Cố định theo phòng',
  };

  String get waterLabel => switch (water) {
    WaterBillingMode.byM3 => 'Theo chỉ số m³',
    WaterBillingMode.byPerson => 'Theo đầu người',
    WaterBillingMode.fixedPerRoom => 'Cố định theo phòng',
  };

  @override
  bool operator ==(Object other) =>
      other is RoomUtilityBillingConfig &&
      other.electricity == electricity &&
      other.water == water;

  @override
  int get hashCode => Object.hash(electricity, water);
}
