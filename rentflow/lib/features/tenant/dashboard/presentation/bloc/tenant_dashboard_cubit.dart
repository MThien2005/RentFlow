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
  const TenantDashboardLoaded(this.dashboards, {this.selectedContractId})
    : assert(dashboards.length > 0);

  final List<TenantDashboard> dashboards;
  final String? selectedContractId;

  TenantDashboard get dashboard => dashboards.firstWhere(
    (item) => item.contract.id == selectedContractId,
    orElse: () => dashboards.first,
  );
}

class TenantDashboardUnlinked extends TenantDashboardState {
  const TenantDashboardUnlinked();
}

class TenantDashboardLinked extends TenantDashboardState {
  const TenantDashboardLinked();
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
      final dashboards = await _repository.getDashboards(tenantId);
      if (!isClosed) {
        if (dashboards.isNotEmpty) {
          emit(TenantDashboardLoaded(dashboards));
        } else {
          final linked = await _repository.hasLinkedProfile(tenantId);
          if (!isClosed) {
            emit(
              linked
                  ? const TenantDashboardLinked()
                  : const TenantDashboardUnlinked(),
            );
          }
        }
      }
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) emit(const TenantDashboardFailure());
    }
  }

  void selectContract(String contractId) {
    final current = state;
    if (current is! TenantDashboardLoaded ||
        !current.dashboards.any((item) => item.contract.id == contractId)) {
      return;
    }
    emit(
      TenantDashboardLoaded(current.dashboards, selectedContractId: contractId),
    );
  }
}
