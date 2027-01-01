import '../repositories/utility_rate_repository.dart';

class RemoveUtilityRate {
  const RemoveUtilityRate(this._repository);
  final UtilityRateRepository _repository;
  Future<String> call({required String propertyId, required String rateId}) =>
      _repository.removeOrArchiveRate(propertyId: propertyId, rateId: rateId);
}
