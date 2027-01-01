import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

RoomRecord _room({required RoomStatus status, int? activeContractRentVnd}) =>
    RoomRecord(
      id: 'room-01',
      code: 'P301',
      propertyId: 'property-01',
      floor: 3,
      areaSqm: 30,
      rentVnd: 10000,
      type: null,
      status: status,
      photoAsset: '',
      activeContractRentVnd: activeContractRentVnd,
    );

void main() {
  test('occupied room displays verified current contract rent', () {
    final room = _room(
      status: RoomStatus.occupied,
      activeContractRentVnd: 6500000,
    );

    expect(room.rentVnd, 10000);
    expect(room.displayedRentVnd, 6500000);
    expect(room.displayedRentLabel, 'Giá hợp đồng');
  });

  test(
    'occupied room does not present list price as a verified contract price',
    () {
      final room = _room(status: RoomStatus.occupied);

      expect(room.displayedRentVnd, isNull);
      expect(room.displayedRentLabel, 'Chưa xác minh giá hợp đồng');
    },
  );

  test(
    'vacant room displays list price even if an old contract value is present',
    () {
      final room = _room(
        status: RoomStatus.vacant,
        activeContractRentVnd: 6500000,
      );

      expect(room.displayedRentVnd, 10000);
      expect(room.displayedRentLabel, 'Giá niêm yết');
    },
  );
}
