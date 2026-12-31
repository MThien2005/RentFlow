import '../entities/service_records.dart';

abstract interface class ServiceRepository {
  Future<ServiceCatalog> getCatalog();

  Future<ServiceItem?> getService(String serviceId);

  Future<ServiceItem> saveService(ServiceItem service);

  Future<ServiceItem> setStatus(String serviceId, ServiceStatus status);
  Future<String> removeOrArchiveService(String serviceId);
}
