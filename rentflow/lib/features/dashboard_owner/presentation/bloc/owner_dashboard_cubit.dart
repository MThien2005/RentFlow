import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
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
    } on FirebaseException catch (error) {
      debugPrint('Owner dashboard Firestore read failed: ${error.code}');
      emit(
        const OwnerDashboardFailure(
          'Chưa thể tải dữ liệu bảng điều khiển. Hãy thử lại.',
        ),
      );
    } catch (error) {
      debugPrint('Owner dashboard read failed: ${error.runtimeType}');
      emit(
        const OwnerDashboardFailure(
          'Chưa thể tải dữ liệu bảng điều khiển. Hãy thử lại.',
        ),
      );
    }
  }
}
