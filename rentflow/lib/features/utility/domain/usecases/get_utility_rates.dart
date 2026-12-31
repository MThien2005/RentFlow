import '../entities/utility_rate.dart';
import '../repositories/utility_rate_repository.dart';

class GetUtilityRates {
  const GetUtilityRates(this._repository);

  final UtilityRateRepository _repository;

  Future<List<UtilityRate>> call(String propertyId) =>
      _repository.getRates(propertyId);
}
