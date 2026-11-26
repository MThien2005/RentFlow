import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/manager_overview.dart';
import '../../domain/usecases/get_manager_overview.dart';

sealed class ManagerOverviewState {
  const ManagerOverviewState();
}

final class ManagerOverviewLoading extends ManagerOverviewState {
  const ManagerOverviewLoading();
}

final class ManagerOverviewFailure extends ManagerOverviewState {
  const ManagerOverviewFailure(this.message);

  final String message;
}

final class ManagerOverviewLoaded extends ManagerOverviewState {
  const ManagerOverviewLoaded(this.overview);

  final ManagerOverview overview;
}

class ManagerOverviewCubit extends Cubit<ManagerOverviewState> {
  ManagerOverviewCubit(this._getOverview)
    : super(const ManagerOverviewLoading());

  final GetManagerOverview _getOverview;

  Future<void> load() async {
    try {
      emit(ManagerOverviewLoaded(await _getOverview()));
    } catch (error) {
      emit(ManagerOverviewFailure('Không thể tải tổng quan: $error'));
    }
  }
}
