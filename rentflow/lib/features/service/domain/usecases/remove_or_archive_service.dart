import '../repositories/service_repository.dart';

class RemoveOrArchiveService {
  const RemoveOrArchiveService(this._repository);
  final ServiceRepository _repository;
  Future<String> call(String serviceId) =>
      _repository.removeOrArchiveService(serviceId);
}
