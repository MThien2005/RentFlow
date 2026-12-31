import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/renter_records.dart';
import '../../domain/usecases/get_renter_detail.dart';
import '../../domain/usecases/remove_renter_profile.dart';

sealed class RenterDetailState {
  const RenterDetailState();
}

final class RenterDetailLoading extends RenterDetailState {
  const RenterDetailLoading();
}

final class RenterDetailFailure extends RenterDetailState {
  const RenterDetailFailure(this.message);

  final String message;
}

final class RenterDetailLoaded extends RenterDetailState {
  const RenterDetailLoaded(this.detail);

  final RenterDetail detail;
}

class RenterDetailCubit extends Cubit<RenterDetailState> {
  RenterDetailCubit(this._getDetail, {RemoveRenterProfile? removeProfile})
    : _removeProfile = removeProfile,
      super(const RenterDetailLoading());

  final GetRenterDetail _getDetail;
  final RemoveRenterProfile? _removeProfile;

  Future<String> removeOrArchive(String renterId) {
    final removeProfile = _removeProfile;
    if (removeProfile == null) {
      throw StateError('Thao tác hồ sơ không được cấu hình.');
    }
    return removeProfile(renterId);
  }

  Future<void> load(String renterId) async {
    try {
      final detail = await _getDetail(renterId);
      emit(
        detail == null
            ? const RenterDetailFailure('Không tìm thấy người thuê.')
            : RenterDetailLoaded(detail),
      );
    } catch (error) {
      emit(RenterDetailFailure('Không thể tải thông tin người thuê: $error'));
    }
  }
}
