import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/renter_records.dart';
import '../../domain/usecases/get_renter_detail.dart';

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
  RenterDetailCubit(this._getDetail) : super(const RenterDetailLoading());

  final GetRenterDetail _getDetail;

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
