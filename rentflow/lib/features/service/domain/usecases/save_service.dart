import '../entities/service_records.dart';
import '../repositories/service_repository.dart';

class SaveService {
  const SaveService(this._repository);

  final ServiceRepository _repository;

  Future<ServiceItem> call(ServiceItem service) =>
      _repository.saveService(service);
}
