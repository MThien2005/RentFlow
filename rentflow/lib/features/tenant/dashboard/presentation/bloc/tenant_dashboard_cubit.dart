import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_dashboard.dart';
import '../../domain/repositories/tenant_dashboard_repository.dart';

sealed class TenantDashboardState {
  const TenantDashboardState();
}

class TenantDashboardLoading extends TenantDashboardState {
  const TenantDashboardLoading();
}

class TenantDashboardLoaded extends TenantDashboardState {
  const TenantDashboardLoaded(this.dashboard);
  final TenantDashboard dashboard;
}

class TenantDashboardFailure extends TenantDashboardState {
  const TenantDashboardFailure();
}

class TenantDashboardCubit extends Cubit<TenantDashboardState> {
  TenantDashboardCubit(this._repository)
    : super(const TenantDashboardLoading());
  final TenantDashboardRepository _repository;

  Future<void> load(String tenantId) async {
    emit(const TenantDashboardLoading());
    try {
      final dashboard = await _repository.getDashboard(tenantId);
      if (!isClosed) emit(TenantDashboardLoaded(dashboard));
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) emit(const TenantDashboardFailure());
    }
  }
}
