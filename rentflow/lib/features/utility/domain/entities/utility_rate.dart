enum UtilityType { electricity, water }

extension UtilityTypeFirestore on UtilityType {
  String get firestoreValue => switch (this) {
    UtilityType.electricity => 'ELECTRICITY',
    UtilityType.water => 'WATER',
  };

  String get unit => switch (this) {
    UtilityType.electricity => 'kWh',
    UtilityType.water => 'm³',
  };

  String get label => switch (this) {
    UtilityType.electricity => 'Điện',
    UtilityType.water => 'Nước',
  };
}

class UtilityRate {
  const UtilityRate({
    required this.id,
    required this.propertyId,
    required this.type,
    required this.unitPrice,
    required this.effectiveFrom,
    required this.effectiveTo,
    required this.createdBy,
  });

  final String id;
  final String propertyId;
  final UtilityType type;
  final int unitPrice;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final String createdBy;

  bool get isCurrent => effectiveTo == null;
}
