import '../entities/utility_rate.dart';

abstract interface class UtilityRateRepository {
  Future<List<UtilityRate>> getRates(String propertyId);

  Future<UtilityRate> setRate({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  });
  Future<String> removeOrArchiveRate({
    required String propertyId,
    required String rateId,
  });
}
