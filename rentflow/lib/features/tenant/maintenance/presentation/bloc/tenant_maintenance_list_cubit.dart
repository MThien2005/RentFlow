import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_maintenance.dart';
import '../../domain/usecases/get_tenant_maintenance_requests.dart';

enum MaintenanceFilter { all, inProgress, completed }

sealed class MaintenanceListState {
  const MaintenanceListState();
}

class MaintenanceListLoading extends MaintenanceListState {
  const MaintenanceListLoading();
}

class MaintenanceListFailure extends MaintenanceListState {
  const MaintenanceListFailure();
}

class MaintenanceListLoaded extends MaintenanceListState {
  const MaintenanceListLoaded(
    this.requests, {
    this.filter = MaintenanceFilter.all,
  });

  final List<TenantMaintenanceRequest> requests;
  final MaintenanceFilter filter;

  bool _matches(TenantMaintenanceRequest r, MaintenanceFilter f) => switch (f) {
    MaintenanceFilter.all => true,
    MaintenanceFilter.inProgress => r.inProgress,
    MaintenanceFilter.completed => r.status == MaintenanceStatus.completed,
  };

  int count(MaintenanceFilter f) =>
      requests.where((r) => _matches(r, f)).length;
  List<TenantMaintenanceRequest> get visible =>
      requests.where((r) => _matches(r, filter)).toList();
}

class TenantMaintenanceListCubit extends Cubit<MaintenanceListState> {
  TenantMaintenanceListCubit(this._getRequests)
    : super(const MaintenanceListLoading());
  final GetTenantMaintenanceRequests _getRequests;

  Future<void> load(String tenantId) async {
    final previous = state;
    if (previous is! MaintenanceListLoaded) {
      emit(const MaintenanceListLoading());
    }
    try {
      final requests = await _getRequests(tenantId);
      if (isClosed) return;
      emit(
        MaintenanceListLoaded(
          requests,
          filter: previous is MaintenanceListLoaded
              ? previous.filter
              : MaintenanceFilter.all,
        ),
      );
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) emit(const MaintenanceListFailure());
    }
  }

  void select(MaintenanceFilter filter) {
    final current = state;
    if (current is MaintenanceListLoaded) {
      emit(MaintenanceListLoaded(current.requests, filter: filter));
    }
  }
}
