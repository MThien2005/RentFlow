import 'dart:async';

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
  StreamSubscription<List<TenantMaintenanceRequest>>? _subscription;
  Completer<void>? _firstSnapshot;
  int _generation = 0;

  Future<void> load(String tenantId) async {
    final generation = ++_generation;
    await _subscription?.cancel();
    final firstSnapshot = Completer<void>();
    _firstSnapshot = firstSnapshot;
    final previous = state;
    if (previous is! MaintenanceListLoaded) {
      emit(const MaintenanceListLoading());
    }
    try {
      _subscription = _getRequests
          .watch(tenantId)
          .listen(
            (requests) {
              if (isClosed || generation != _generation) return;
              final current = state;
              emit(
                MaintenanceListLoaded(
                  requests,
                  filter: current is MaintenanceListLoaded
                      ? current.filter
                      : previous is MaintenanceListLoaded
                      ? previous.filter
                      : MaintenanceFilter.all,
                ),
              );
              if (!firstSnapshot.isCompleted) firstSnapshot.complete();
            },
            onError: (Object error, StackTrace stackTrace) {
              addError(error, stackTrace);
              if (!isClosed && generation == _generation) {
                emit(const MaintenanceListFailure());
              }
              if (!firstSnapshot.isCompleted) firstSnapshot.complete();
            },
          );
      await firstSnapshot.future;
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed && generation == _generation) {
        emit(const MaintenanceListFailure());
      }
      if (!firstSnapshot.isCompleted) firstSnapshot.complete();
    }
  }

  @override
  Future<void> close() async {
    _generation++;
    if (!(_firstSnapshot?.isCompleted ?? true)) _firstSnapshot!.complete();
    await _subscription?.cancel();
    return super.close();
  }

  void select(MaintenanceFilter filter) {
    final current = state;
    if (current is MaintenanceListLoaded) {
      emit(MaintenanceListLoaded(current.requests, filter: filter));
    }
  }
}
