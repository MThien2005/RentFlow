import '../../domain/entities/service_records.dart';

enum ServiceStatusFilter { all, active, paused }

class ServiceState {
  const ServiceState({
    required this.isLoading,
    this.catalog,
    this.searchQuery = '',
    this.statusFilter = ServiceStatusFilter.all,
    this.billingFilter,
    this.errorMessage,
  });

  final bool isLoading;
  final ServiceCatalog? catalog;
  final String searchQuery;
  final ServiceStatusFilter statusFilter;
  final ServiceBillingType? billingFilter;
  final String? errorMessage;

  List<ServiceItem> get filteredServices {
    final query = searchQuery.trim().toLowerCase();
    return (catalog?.services ?? const <ServiceItem>[])
        .where((service) {
          final matchesStatus = switch (statusFilter) {
            ServiceStatusFilter.all => true,
            ServiceStatusFilter.active =>
              service.status == ServiceStatus.active,
            ServiceStatusFilter.paused =>
              service.status == ServiceStatus.paused,
          };
          final matchesBilling =
              billingFilter == null || service.billingType == billingFilter;
          final matchesQuery =
              query.isEmpty || service.name.toLowerCase().contains(query);
          return matchesStatus && matchesBilling && matchesQuery;
        })
        .toList(growable: false);
  }

  int countFor(ServiceStatusFilter filter) {
    final services = catalog?.services ?? const <ServiceItem>[];
    return switch (filter) {
      ServiceStatusFilter.all => services.length,
      ServiceStatusFilter.active =>
        services.where((item) => item.status == ServiceStatus.active).length,
      ServiceStatusFilter.paused =>
        services.where((item) => item.status == ServiceStatus.paused).length,
    };
  }

  ServiceState copyWith({
    bool? isLoading,
    ServiceCatalog? catalog,
    String? searchQuery,
    ServiceStatusFilter? statusFilter,
    ServiceBillingType? billingFilter,
    bool clearBillingFilter = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ServiceState(
      isLoading: isLoading ?? this.isLoading,
      catalog: catalog ?? this.catalog,
      searchQuery: searchQuery ?? this.searchQuery,
      statusFilter: statusFilter ?? this.statusFilter,
      billingFilter: clearBillingFilter
          ? null
          : billingFilter ?? this.billingFilter,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
