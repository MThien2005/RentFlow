import '../entities/service_records.dart';
import '../repositories/service_repository.dart';

class GetServiceCatalog {
  const GetServiceCatalog(this._repository);

  final ServiceRepository _repository;

  Future<ServiceCatalog> call() => _repository.getCatalog();
}
