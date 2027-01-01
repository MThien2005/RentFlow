import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/service/data/models/service_model.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';

void main() {
  test('maps the persisted service fields without losing scope or status', () {
    final service = ServiceModel.fromMap(
      id: 'internet',
      data: {
        'service_name': 'Internet',
        'description': 'Phí mạng',
        'pricing_type': 'FIXED',
        'price': 100000,
        'unit': 'tháng',
        'service_status': 'PAUSED',
        'scope_type': 'SELECTED_ROOMS',
        'property_ids': <String>[],
        'room_ids': ['room-a'],
      },
      activeRoomCount: 0,
    );

    expect(service.id, 'internet');
    expect(service.status, ServiceStatus.paused);
    expect(service.scopeType, ServiceScopeType.selectedRooms);
    expect(service.roomIds, ['room-a']);
    expect(service.priceVnd, 100000);
  });

  test('rejects malformed or negative persisted service prices', () {
    expect(
      () => ServiceModel.fromMap(
        id: 'invalid',
        data: {
          'service_name': 'Internet',
          'description': '',
          'pricing_type': 'FIXED',
          'price': -1,
          'unit': 'tháng',
          'service_status': 'ACTIVE',
          'scope_type': 'ENTIRE_SYSTEM',
          'property_ids': <String>[],
          'room_ids': <String>[],
        },
        activeRoomCount: 0,
      ),
      throwsFormatException,
    );
  });

  test('requires the complete persisted service schema', () {
    expect(
      () => ServiceModel.fromMap(
        id: 'legacy',
        data: {
          'service_name': 'Internet',
          'description': '',
          'pricing_type': 'FIXED',
          'price': 100000,
        },
        activeRoomCount: 0,
      ),
      throwsFormatException,
    );
  });

  test('copyWith can assign a Firestore document id', () {
    const service = ServiceItem(
      id: '',
      name: 'Internet',
      billingType: ServiceBillingType.fixedPerRoom,
      priceVnd: 10,
      unit: 'tháng',
      description: '',
      status: ServiceStatus.active,
      scopeType: ServiceScopeType.entireSystem,
      propertyIds: [],
      roomIds: [],
      invoicesCalculated: 0,
    );

    expect(service.copyWith(id: 'service-1').id, 'service-1');
  });
}
