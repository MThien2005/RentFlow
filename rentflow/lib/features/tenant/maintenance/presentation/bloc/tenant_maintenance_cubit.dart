import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_maintenance.dart';
import '../../domain/usecases/get_maintenance_rooms.dart';
import '../../domain/usecases/submit_maintenance_request.dart';

enum MaintenanceFormStatus { loading, ready, submitting, success, loadFailed }

class MaintenanceFormState {
  const MaintenanceFormState({
    this.status = MaintenanceFormStatus.loading,
    this.rooms = const [],
    this.roomId,
    this.issueType = MaintenanceIssueType.water,
    this.description = '',
    this.imagePaths = const [],
    this.showErrors = false,
    this.submitError,
  });

  final MaintenanceFormStatus status;
  final List<TenantMaintenanceRoom> rooms;
  final String? roomId;
  final MaintenanceIssueType issueType;
  final String description;
  final List<String> imagePaths;
  final bool showErrors;
  final String? submitError;

  bool get descriptionValid => description.trim().isNotEmpty;
  bool get canAddImage => imagePaths.length < MaintenanceRequestDraft.maxImages;

  MaintenanceFormState copyWith({
    MaintenanceFormStatus? status,
    List<TenantMaintenanceRoom>? rooms,
    String? roomId,
    MaintenanceIssueType? issueType,
    String? description,
    List<String>? imagePaths,
    bool? showErrors,
    String? submitError,
    bool clearError = false,
  }) => MaintenanceFormState(
    status: status ?? this.status,
    rooms: rooms ?? this.rooms,
    roomId: roomId ?? this.roomId,
    issueType: issueType ?? this.issueType,
    description: description ?? this.description,
    imagePaths: imagePaths ?? this.imagePaths,
    showErrors: showErrors ?? this.showErrors,
    submitError: clearError ? null : submitError ?? this.submitError,
  );
}

class TenantMaintenanceCubit extends Cubit<MaintenanceFormState> {
  TenantMaintenanceCubit(this._getRooms, this._submit)
    : super(const MaintenanceFormState());

  final String _requestId = _newRequestId();

  final GetMaintenanceRooms _getRooms;
  final SubmitMaintenanceRequest _submit;

  Future<void> load(String tenantId) async {
    emit(const MaintenanceFormState());
    try {
      final rooms = await _getRooms(tenantId);
      if (isClosed) return;
      emit(
        MaintenanceFormState(
          status: MaintenanceFormStatus.ready,
          rooms: rooms,
          roomId: rooms.isEmpty ? null : rooms.first.id,
        ),
      );
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) {
        emit(
          const MaintenanceFormState(status: MaintenanceFormStatus.loadFailed),
        );
      }
    }
  }

  void selectRoom(String id) => emit(state.copyWith(roomId: id));
  void selectIssue(MaintenanceIssueType type) =>
      emit(state.copyWith(issueType: type));
  void setDescription(String value) =>
      emit(state.copyWith(description: value, clearError: true));

  /// Adds picked images, ignoring anything beyond the 5-image limit.
  void addImages(List<String> paths) {
    final room = MaintenanceRequestDraft.maxImages - state.imagePaths.length;
    if (room <= 0) return;
    final fresh = paths
        .where((path) => !state.imagePaths.contains(path))
        .take(room);
    emit(state.copyWith(imagePaths: [...state.imagePaths, ...fresh]));
  }

  void removeImage(String path) => emit(
    state.copyWith(
      imagePaths: [
        for (final item in state.imagePaths)
          if (item != path) item,
      ],
    ),
  );

  Future<void> submit(String tenantId) async {
    if (state.status == MaintenanceFormStatus.submitting) return;
    if (!state.descriptionValid || state.roomId == null) {
      emit(state.copyWith(showErrors: true));
      return;
    }
    emit(
      state.copyWith(
        status: MaintenanceFormStatus.submitting,
        showErrors: true,
        clearError: true,
      ),
    );
    try {
      await _submit(
        MaintenanceRequestDraft(
          tenantId: tenantId,
          roomId: state.roomId!,
          issueType: state.issueType,
          description: state.description,
          imagePaths: state.imagePaths,
          requestId: _requestId,
        ),
      );
      if (!isClosed) {
        emit(state.copyWith(status: MaintenanceFormStatus.success));
      }
    } on MaintenanceSubmissionException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: MaintenanceFormStatus.ready,
            submitError: error.message,
          ),
        );
      }
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) {
        emit(
          state.copyWith(
            status: MaintenanceFormStatus.ready,
            submitError: 'Không thể gửi yêu cầu. Vui lòng thử lại.',
          ),
        );
      }
    }
  }

  static String _newRequestId() =>
      'MR_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
}
