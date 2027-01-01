import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/room/data/models/room_utility_billing_config_model.dart';
import 'package:rentflow/features/room/domain/entities/room_utility_billing_config.dart';

void main() {
  test('reads old room documents with the meter-based defaults', () {
    expect(
      RoomUtilityBillingConfigModel.fromMap(const {}),
      const RoomUtilityBillingConfig(),
    );
  });

  test('round trips every supported electricity and water mode', () {
    for (final electricity in ElectricityBillingMode.values) {
      for (final water in WaterBillingMode.values) {
        final config = RoomUtilityBillingConfig(
          electricity: electricity,
          water: water,
        );
        expect(
          RoomUtilityBillingConfigModel.fromMap(
            RoomUtilityBillingConfigModel.toMap(config),
          ),
          config,
        );
      }
    }
  });

  test('rejects unknown calculation modes instead of silently guessing', () {
    expect(
      () => RoomUtilityBillingConfigModel.fromMap(const {
        'electricity_billing_mode': 'BY_PERSON',
      }),
      throwsFormatException,
    );
    expect(
      () => RoomUtilityBillingConfigModel.fromMap(const {
        'water_billing_mode': 'BY_KWH',
      }),
      throwsFormatException,
    );
  });
}
