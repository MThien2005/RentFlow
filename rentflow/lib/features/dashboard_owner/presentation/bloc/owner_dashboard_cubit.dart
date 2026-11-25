import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/get_owner_dashboard.dart';
import 'owner_dashboard_state.dart';

class OwnerDashboardCubit extends Cubit<OwnerDashboardState> {
  OwnerDashboardCubit(GetOwnerDashboard getDashboard)
    : _getDashboard = getDashboard,
      super(const OwnerDashboardLoading());

  final GetOwnerDashboard _getDashboard;

  Future<void> load() async {
    emit(const OwnerDashboardLoading());
    try {
      emit(OwnerDashboardLoaded(await _getDashboard()));
    } catch (_) {
      emit(
        const OwnerDashboardFailure(
          'Chưa thể tải dữ liệu bảng điều khiển. Hãy thử lại.',
        ),
      );
    }
  }
}
