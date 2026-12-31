import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/service_records.dart';
import '../../domain/usecases/get_service_catalog.dart';
import '../../domain/usecases/save_service.dart';
import '../../domain/usecases/set_service_status.dart';
import '../../domain/usecases/remove_or_archive_service.dart';
import 'service_state.dart';

class ServiceCubit extends Cubit<ServiceState> {
  ServiceCubit({
    required GetServiceCatalog getCatalog,
    required SaveService saveService,
    required SetServiceStatus setStatus,
    required RemoveOrArchiveService removeService,
  }) : _getCatalog = getCatalog,
       _saveService = saveService,
       _setStatus = setStatus,
       _removeService = removeService,
       super(const ServiceState(isLoading: true));

  final GetServiceCatalog _getCatalog;
  final SaveService _saveService;
  final SetServiceStatus _setStatus;
  final RemoveOrArchiveService _removeService;
  int _generation = 0;

  void reset() {
    _generation++;
    emit(const ServiceState(isLoading: false));
  }

  Future<void> load() async {
    final generation = ++_generation;
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final catalog = await _getCatalog();
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(isLoading: false, catalog: catalog));
    } catch (error) {
      if (isClosed || generation != _generation) return;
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
    bool reloadAfterSave = true,
  }) async {
    final generation = _generation;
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
        invoicesCalculated: null,
      ),
    );
    if (isClosed || generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    if (reloadAfterSave) await load();
    return saved;
  }

  Future<ServiceItem> updateService(ServiceItem service) async {
    final generation = _generation;
    final saved = await _saveService(service);
    if (isClosed || generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    await load();
    return saved;
  }

  Future<ServiceItem> changeStatus(
    String serviceId,
    ServiceStatus status,
  ) async {
    final generation = _generation;
    final updated = await _setStatus(serviceId, status);
    if (isClosed || generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    await load();
    return updated;
  }

  Future<String> removeService(String serviceId) async {
    final generation = _generation;
    final action = await _removeService(serviceId);
    if (isClosed || generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    await load();
    return action;
  }
}
