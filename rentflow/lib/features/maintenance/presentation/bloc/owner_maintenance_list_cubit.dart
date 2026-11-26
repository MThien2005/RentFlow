import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_repair_request.dart';
import '../../domain/usecases/owner_maintenance_usecases.dart';

enum OwnerRepairFilter { all, processing, completed, rejected }

sealed class OwnerMaintenanceListState {
  const OwnerMaintenanceListState();
}

final class OwnerMaintenanceListLoading extends OwnerMaintenanceListState {
  const OwnerMaintenanceListLoading();
}

final class OwnerMaintenanceListFailure extends OwnerMaintenanceListState {
  const OwnerMaintenanceListFailure(this.message);

  final String message;
}

final class OwnerMaintenanceListLoaded extends OwnerMaintenanceListState {
  const OwnerMaintenanceListLoaded({
    required this.directory,
    this.query = '',
    this.filter = OwnerRepairFilter.all,
    this.propertyId,
  });

  final OwnerRepairDirectory directory;
  final String query;
  final OwnerRepairFilter filter;
  final String? propertyId;

  List<OwnerRepairRequest> get visible {
    final text = query.trim().toLowerCase();
    return directory.requests.where((request) {
      if (propertyId != null && request.propertyId != propertyId) return false;
      final matchesFilter = switch (filter) {
        OwnerRepairFilter.all => true,
        // Waiting and in-progress requests are both still being handled.
        OwnerRepairFilter.processing =>
          request.status == RepairStatus.open ||
              request.status == RepairStatus.inProgress,
        OwnerRepairFilter.completed => request.status == RepairStatus.completed,
        OwnerRepairFilter.rejected => request.status == RepairStatus.rejected,
      };
      return matchesFilter &&
          (text.isEmpty ||
              request.code.toLowerCase().contains(text) ||
              request.title.toLowerCase().contains(text) ||
              request.roomCode.toLowerCase().contains(text) ||
              request.tenantName.toLowerCase().contains(text));
    }).toList();
  }

  OwnerMaintenanceListLoaded copyWith({
    OwnerRepairDirectory? directory,
    String? query,
    OwnerRepairFilter? filter,
    String? propertyId,
    bool clearProperty = false,
  }) => OwnerMaintenanceListLoaded(
    directory: directory ?? this.directory,
    query: query ?? this.query,
    filter: filter ?? this.filter,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
  );
}

class OwnerMaintenanceListCubit extends Cubit<OwnerMaintenanceListState> {
  OwnerMaintenanceListCubit(this._getRepairs)
    : super(const OwnerMaintenanceListLoading());

  final GetOwnerRepairs _getRepairs;

  Future<void> load() async {
    try {
      final directory = await _getRepairs();
      final current = state;
      emit(
        current is OwnerMaintenanceListLoaded
            ? current.copyWith(directory: directory)
            : OwnerMaintenanceListLoaded(directory: directory),
      );
    } catch (error) {
      emit(
        OwnerMaintenanceListFailure('Không thể tải yêu cầu sửa chữa: $error'),
      );
    }
  }

  void search(String value) {
    final current = state;
    if (current is OwnerMaintenanceListLoaded) {
      emit(current.copyWith(query: value));
    }
  }

  void setFilter(OwnerRepairFilter filter) {
    final current = state;
    if (current is OwnerMaintenanceListLoaded) {
      emit(current.copyWith(filter: filter));
    }
  }

  void filterByProperty(String? propertyId) {
    final current = state;
    if (current is OwnerMaintenanceListLoaded) {
      emit(
        propertyId == null
            ? current.copyWith(clearProperty: true)
            : current.copyWith(propertyId: propertyId),
      );
    }
  }
}
