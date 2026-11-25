import '../entities/service_records.dart';
import '../repositories/service_repository.dart';

class SetServiceStatus {
  const SetServiceStatus(this._repository);

  final ServiceRepository _repository;

  Future<ServiceItem> call(String serviceId, ServiceStatus status) =>
      _repository.setStatus(serviceId, status);
}
