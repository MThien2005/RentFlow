import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/renter_records.dart';
import '../../domain/usecases/get_renter_directory.dart';
import '../../domain/usecases/get_renter_detail.dart';
import '../../domain/usecases/save_renter.dart';

enum RenterFormStatus { loading, loadFailed, ready, saving, saved, failure }

class RenterFormState {
  const RenterFormState({
    this.status = RenterFormStatus.loading,
    this.vacantRooms = const [],
    this.initial,
    this.message,
  });

  final RenterFormStatus status;
  final List<RenterRoomOption> vacantRooms;
  final RenterProfile? initial;
  final String? message;

  RenterFormState copyWith({
    RenterFormStatus? status,
    List<RenterRoomOption>? vacantRooms,
    RenterProfile? initial,
    String? message,
  }) => RenterFormState(
    status: status ?? this.status,
    vacantRooms: vacantRooms ?? this.vacantRooms,
    initial: initial ?? this.initial,
    message: message,
  );
}

class RenterFormCubit extends Cubit<RenterFormState> {
  RenterFormCubit({
    required GetRenterDirectory getDirectory,
    required GetRenterDetail getDetail,
    required SaveRenter saveRenter,
    this.renterId,
  }) : _getDirectory = getDirectory,
       _getDetail = getDetail,
       _saveRenter = saveRenter,
       super(const RenterFormState());

  final GetRenterDirectory _getDirectory;
  final GetRenterDetail _getDetail;
  final SaveRenter _saveRenter;
  final String? renterId;

  bool get isEditing => renterId != null;

  Future<void> load() async {
    try {
      final id = renterId;
      if (id != null) {
        final detail = await _getDetail(id);
        if (detail == null) {
          emit(
            state.copyWith(
              status: RenterFormStatus.loadFailed,
              message: 'Không tìm thấy người thuê.',
            ),
          );
          return;
        }
        emit(
          state.copyWith(
            status: RenterFormStatus.ready,
            initial: detail.profile,
          ),
        );
        return;
      }
      final directory = await _getDirectory();
      emit(
        state.copyWith(
          status: RenterFormStatus.ready,
          vacantRooms: directory.vacantRooms,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: RenterFormStatus.loadFailed,
          message: 'Không thể tải biểu mẫu: $error',
        ),
      );
    }
  }

  Future<void> save(RenterDraft draft) async {
    emit(state.copyWith(status: RenterFormStatus.saving));
    try {
      await _saveRenter(draft, renterId: renterId);
      emit(state.copyWith(status: RenterFormStatus.saved));
    } on RenterException catch (error) {
      emit(
        state.copyWith(
          status: RenterFormStatus.failure,
          message: error.message,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          status: RenterFormStatus.failure,
          message: 'Không thể lưu người thuê: $error',
        ),
      );
    }
  }
}
