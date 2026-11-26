import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/entities/auth_user.dart';
import '../../domain/entities/manager_assignment.dart';
import '../../domain/usecases/manager_usecases.dart';

sealed class ManagerListState {
  const ManagerListState();
}

final class ManagerListLoading extends ManagerListState {
  const ManagerListLoading();
}

final class ManagerListFailure extends ManagerListState {
  const ManagerListFailure(this.message);

  final String message;
}

final class ManagerListLoaded extends ManagerListState {
  const ManagerListLoaded({
    required this.directory,
    this.query = '',
    this.status,
  });

  final ManagerDirectory directory;
  final String query;
  final ManagerStatus? status;

  int count(ManagerStatus value) =>
      directory.managers.where((m) => m.status == value).length;

  List<ManagerAssignment> get visible {
    final text = query.trim().toLowerCase();
    return [
      for (final m in directory.managers)
        if ((status == null || m.status == status) &&
            (text.isEmpty ||
                m.fullName.toLowerCase().contains(text) ||
                m.email.toLowerCase().contains(text) ||
                m.phone.contains(text) ||
                directory
                    .propertyName(m.propertyId)
                    .toLowerCase()
                    .contains(text)))
          m,
    ];
  }

  ManagerListLoaded copyWith({
    ManagerDirectory? directory,
    String? query,
    ManagerStatus? status,
    bool clearStatus = false,
  }) => ManagerListLoaded(
    directory: directory ?? this.directory,
    query: query ?? this.query,
    status: clearStatus ? null : status ?? this.status,
  );
}

class ManagerListCubit extends Cubit<ManagerListState> {
  ManagerListCubit(this._getManagers, this._actor)
    : super(const ManagerListLoading());

  final GetManagers _getManagers;
  final AuthUser _actor;

  Future<void> load() async {
    try {
      final directory = await _getManagers(_actor);
      final current = state;
      emit(
        current is ManagerListLoaded
            ? current.copyWith(directory: directory)
            : ManagerListLoaded(directory: directory),
      );
    } catch (error) {
      emit(ManagerListFailure('Không thể tải danh sách quản lý viên: $error'));
    }
  }

  void search(String value) {
    final current = state;
    if (current is ManagerListLoaded) emit(current.copyWith(query: value));
  }

  void filterStatus(ManagerStatus? status) {
    final current = state;
    if (current is ManagerListLoaded) {
      emit(
        status == null
            ? current.copyWith(clearStatus: true)
            : current.copyWith(status: status),
      );
    }
  }
}
