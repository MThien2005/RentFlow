import '../../domain/entities/utility_rate.dart';
import '../../domain/repositories/utility_rate_repository.dart';
import '../datasources/firestore_utility_rate_data_source.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

class FirestoreUtilityRateRepository implements UtilityRateRepository {
  const FirestoreUtilityRateRepository(this._dataSource, [this._lifecycleApi]);

  final FirestoreUtilityRateDataSource _dataSource;
  final LifecycleApiDataSource? _lifecycleApi;

  @override
  Future<List<UtilityRate>> getRates(String propertyId) =>
      _dataSource.getRates(propertyId);

  @override
  Future<UtilityRate> setRate({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  }) => _dataSource.setRate(
    propertyId: propertyId,
    type: type,
    unitPrice: unitPrice,
  );

  @override
  Future<String> removeOrArchiveRate({
    required String propertyId,
    required String rateId,
  }) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError('Hybrid Backend chưa được cấu hình cho đơn giá.');
    }
    return api.removeOrArchiveUtilityRate(
      propertyId: propertyId,
      rateId: rateId,
    );
  }
}
