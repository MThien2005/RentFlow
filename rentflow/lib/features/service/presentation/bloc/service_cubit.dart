import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/service_records.dart';
import '../../domain/usecases/get_service_catalog.dart';
import '../../domain/usecases/save_service.dart';
import '../../domain/usecases/set_service_status.dart';
import 'service_state.dart';

class ServiceCubit extends Cubit<ServiceState> {
  ServiceCubit({
    required GetServiceCatalog getCatalog,
    required SaveService saveService,
    required SetServiceStatus setStatus,
  }) : _getCatalog = getCatalog,
       _saveService = saveService,
       _setStatus = setStatus,
       super(const ServiceState(isLoading: true));

  final GetServiceCatalog _getCatalog;
  final SaveService _saveService;
  final SetServiceStatus _setStatus;

  Future<void> load() async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final catalog = await _getCatalog();
      emit(state.copyWith(isLoading: false, catalog: catalog));
    } catch (error) {
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Không thể tải dịch vụ: $error',
        ),
      );
    }
  }

  void search(String value) => emit(state.copyWith(searchQuery: value));

  void setStatusFilter(ServiceStatusFilter filter) =>
      emit(state.copyWith(statusFilter: filter));

  void setBillingFilter(ServiceBillingType? filter) => emit(
    filter == null
        ? state.copyWith(clearBillingFilter: true)
        : state.copyWith(billingFilter: filter),
  );

  ServiceItem? serviceById(String id) {
    final services = state.catalog?.services ?? const <ServiceItem>[];
    for (final service in services) {
      if (service.id == id) return service;
    }
    return null;
  }

  Future<ServiceItem> createService({
    required ServiceDraft draft,
    required ServiceScopeType scopeType,
    required List<String> propertyIds,
    required List<String> roomIds,
  }) async {
    final saved = await _saveService(
      ServiceItem(
        id: '',
        name: draft.name,
        billingType: draft.billingType,
        priceVnd: draft.priceVnd,
        unit: draft.unit,
        description: draft.description,
        status: ServiceStatus.active,
        scopeType: scopeType,
        propertyIds: propertyIds,
        roomIds: roomIds,
        invoicesCalculated: 0,
      ),
    );
    await load();
    return saved;
  }

  Future<ServiceItem> updateService(ServiceItem service) async {
    final saved = await _saveService(service);
    await load();
    return saved;
  }

  Future<ServiceItem> changeStatus(
    String serviceId,
    ServiceStatus status,
  ) async {
    final updated = await _setStatus(serviceId, status);
    await load();
    return updated;
  }
}
