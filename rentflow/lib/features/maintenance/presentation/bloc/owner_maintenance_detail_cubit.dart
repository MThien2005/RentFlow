import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_repair_request.dart';
import '../../domain/usecases/owner_maintenance_usecases.dart';

sealed class OwnerMaintenanceDetailState {
  const OwnerMaintenanceDetailState();
}

final class OwnerMaintenanceDetailLoading extends OwnerMaintenanceDetailState {
  const OwnerMaintenanceDetailLoading();
}

final class OwnerMaintenanceDetailFailure extends OwnerMaintenanceDetailState {
  const OwnerMaintenanceDetailFailure(this.message);

  final String message;
}

final class OwnerMaintenanceDetailLoaded extends OwnerMaintenanceDetailState {
  const OwnerMaintenanceDetailLoaded({
    required this.request,
    this.updating = false,
    this.notice,
  });

  final OwnerRepairRequest request;
  final bool updating;
  final String? notice;
}

class OwnerMaintenanceDetailCubit extends Cubit<OwnerMaintenanceDetailState> {
  OwnerMaintenanceDetailCubit({
    required GetOwnerRepair getRepair,
    required UpdateOwnerRepairStatus updateStatus,
    required this.requestId,
  }) : _getRepair = getRepair,
       _updateStatus = updateStatus,
       super(const OwnerMaintenanceDetailLoading());

  final GetOwnerRepair _getRepair;
  final UpdateOwnerRepairStatus _updateStatus;
  final String requestId;

  Future<void> load() async {
    try {
      final request = await _getRepair(requestId);
      emit(
        request == null
            ? const OwnerMaintenanceDetailFailure(
                'Không tìm thấy yêu cầu sửa chữa.',
              )
            : OwnerMaintenanceDetailLoaded(request: request),
      );
    } catch (error) {
      emit(OwnerMaintenanceDetailFailure('Không thể tải yêu cầu: $error'));
    }
  }

  Future<void> changeStatus(
    RepairStatus status,
    String successMessage, {
    String resolutionNote = '',
  }) async {
    final current = state;
    if (current is! OwnerMaintenanceDetailLoaded || current.updating) return;
    emit(
      OwnerMaintenanceDetailLoaded(request: current.request, updating: true),
    );
    try {
      await _updateStatus(
        requestId,
        status,
        resolutionNote: resolutionNote,
      );
    } catch (error) {
      emit(
        OwnerMaintenanceDetailLoaded(
          request: current.request,
          notice: '$error',
        ),
      );
      return;
    }

    try {
      final request = await _getRepair(requestId);
      if (request == null) {
        emit(
          const OwnerMaintenanceDetailFailure(
            'Đã cập nhật nhưng không thể tải lại yêu cầu.',
          ),
        );
        return;
      }
      emit(
        OwnerMaintenanceDetailLoaded(request: request, notice: successMessage),
      );
    } catch (error) {
      emit(
        OwnerMaintenanceDetailFailure(
          'Đã cập nhật nhưng không thể tải lại yêu cầu: $error',
        ),
      );
    }
  }
}
