import '../entities/utility_rate.dart';
import '../repositories/utility_rate_repository.dart';

class SetUtilityRate {
  const SetUtilityRate(this._repository);

  final UtilityRateRepository _repository;

  Future<UtilityRate> call({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  }) => _repository.setRate(
    propertyId: propertyId,
    type: type,
    unitPrice: unitPrice,
  );
}
