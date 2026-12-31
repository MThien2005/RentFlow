import '../../domain/entities/service_records.dart';
import '../../domain/repositories/service_repository.dart';
import '../datasources/firestore_service_data_source.dart';
import '../../../lifecycle/data/lifecycle_api_data_source.dart';

class FirestoreServiceRepository implements ServiceRepository {
  const FirestoreServiceRepository(this._dataSource, [this._lifecycleApi]);

  final FirestoreServiceDataSource _dataSource;
  final LifecycleApiDataSource? _lifecycleApi;

  @override
  Future<ServiceCatalog> getCatalog() => _dataSource.getCatalog();

  @override
  Future<ServiceItem?> getService(String serviceId) =>
      _dataSource.getService(serviceId);

  @override
  Future<ServiceItem> saveService(ServiceItem service) =>
      _dataSource.saveService(service);

  @override
  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status) =>
      _dataSource.setStatus(serviceId, status);

  @override
  Future<String> removeOrArchiveService(String serviceId) async {
    final api = _lifecycleApi;
    if (api == null) {
      throw StateError('Hybrid Backend chưa được cấu hình cho dịch vụ.');
    }
    return api.removeOrArchiveService(serviceId);
  }
}
