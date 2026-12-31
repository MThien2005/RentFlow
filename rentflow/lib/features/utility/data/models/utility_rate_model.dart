import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/utility_rate.dart';

class UtilityRateModel {
  const UtilityRateModel._();

  static UtilityRate fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) => fromMap(snapshot.id, snapshot.data());

  static UtilityRate fromMap(String id, Map<String, dynamic> data) {
    final propertyId = data['property_id'];
    final type = switch (data['utility_type']) {
      'ELECTRICITY' => UtilityType.electricity,
      'WATER' => UtilityType.water,
      _ => throw const FormatException('Loại đơn giá tiện ích không hợp lệ.'),
    };
    final price = data['unit_price'];
    final unit = data['unit'];
    final createdBy = data['created_by'];
    final from = data['effective_from'];
    final to = data['effective_to'];
    if (propertyId is! String ||
        propertyId.isEmpty ||
        price is! int ||
        price < 0 ||
        price > 1000000000000 ||
        unit != type.unit ||
        createdBy is! String ||
        createdBy.isEmpty ||
        from is! Timestamp ||
        (to != null && to is! Timestamp) ||
        (to is Timestamp && !to.toDate().isAfter(from.toDate()))) {
      throw const FormatException('Dữ liệu đơn giá tiện ích không hợp lệ.');
    }
    return UtilityRate(
      id: id,
      propertyId: propertyId,
      type: type,
      unitPrice: price,
      effectiveFrom: from.toDate(),
      effectiveTo: (to as Timestamp?)?.toDate(),
      createdBy: createdBy,
    );
  }

  static Map<String, dynamic> createData({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
    required String ownerId,
  }) => {
    'property_id': propertyId,
    'utility_type': type.firestoreValue,
    'unit': type.unit,
    'unit_price': unitPrice,
    'effective_from': FieldValue.serverTimestamp(),
    'effective_to': null,
    'created_by': ownerId,
  };
}
