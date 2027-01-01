import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/utility/data/models/utility_rate_model.dart';
import 'package:rentflow/features/utility/domain/entities/utility_rate.dart';

void main() {
  test('maps an electricity rate and its effective period', () {
    final effectiveFrom = Timestamp.fromDate(DateTime.utc(2026, 12, 1));
    final rate = UtilityRateModel.fromMap('rate-1', {
      'property_id': 'home-1',
      'utility_type': 'ELECTRICITY',
      'unit': 'kWh',
      'unit_price': 3500,
      'effective_from': effectiveFrom,
      'effective_to': null,
      'created_by': 'owner-1',
    });

    expect(rate.type, UtilityType.electricity);
    expect(rate.unitPrice, 3500);
    expect(rate.effectiveFrom, effectiveFrom.toDate());
    expect(rate.isCurrent, isTrue);
  });

  test('rejects unit/type mismatches and invalid prices', () {
    expect(
      () => UtilityRateModel.fromMap('invalid', {
        'property_id': 'home-1',
        'utility_type': 'WATER',
        'unit': 'kWh',
        'unit_price': -1,
        'effective_from': Timestamp.now(),
        'effective_to': null,
        'created_by': 'owner-1',
      }),
      throwsFormatException,
    );
  });
}
