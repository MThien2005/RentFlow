import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/entities/auth_user.dart';
import '../../domain/entities/manager_assignment.dart';
import '../../domain/usecases/manager_usecases.dart';

sealed class ManagerDetailState {
  const ManagerDetailState();
}

final class ManagerDetailLoading extends ManagerDetailState {
  const ManagerDetailLoading();
}

final class ManagerDetailFailure extends ManagerDetailState {
  const ManagerDetailFailure(this.message);

  final String message;
}

final class ManagerDetailLoaded extends ManagerDetailState {
  const ManagerDetailLoaded({
    required this.manager,
    required this.directory,
    this.busy = false,
    this.notice,
  });

  final ManagerAssignment manager;
  final ManagerDirectory directory;
  final bool busy;
  final String? notice;
}

class ManagerDetailCubit extends Cubit<ManagerDetailState> {
  ManagerDetailCubit({
    required GetManager getManager,
    required GetManagers getManagers,
    required SetManagerStatus setStatus,
    required ChangeManagerProperty changeProperty,
    required ChangeManagerProperties changeProperties,
    required AuthUser actor,
    required this.managerId,
  }) : _getManager = getManager,
       _getManagers = getManagers,
       _setStatus = setStatus,
       _changeProperty = changeProperty,
       _changeProperties = changeProperties,
       _actor = actor,
       super(const ManagerDetailLoading());

  final GetManager _getManager;
  final GetManagers _getManagers;
  final SetManagerStatus _setStatus;
  final ChangeManagerProperty _changeProperty;
  final ChangeManagerProperties _changeProperties;
  final AuthUser _actor;
  final String managerId;

  Future<ManagerDetailLoaded> _fetch({String? notice}) async {
    final manager = await _getManager(_actor, managerId);
    final directory = await _getManagers(_actor);
    return ManagerDetailLoaded(
      manager: manager,
      directory: directory,
      notice: notice,
    );
  }

  Future<void> load() async {
    try {
      emit(await _fetch());
    } catch (error) {
      emit(ManagerDetailFailure('$error'));
    }
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    final current = state;
    if (current is! ManagerDetailLoaded || current.busy) return;
    emit(
      ManagerDetailLoaded(
        manager: current.manager,
        directory: current.directory,
        busy: true,
      ),
    );
    try {
      await action();
      emit(await _fetch(notice: success));
    } catch (error) {
      emit(
        ManagerDetailLoaded(
          manager: current.manager,
          directory: current.directory,
          notice: '$error',
        ),
      );
    }
  }

  Future<void> suspend() => _run(
    () => _setStatus(_actor, managerId, ManagerStatus.suspended),
    'Đã tạm khóa quản lý viên.',
  );

  Future<void> activate() => _run(
    () => _setStatus(_actor, managerId, ManagerStatus.active),
    'Đã kích hoạt lại quản lý viên.',
  );

  Future<void> revoke() => _run(
    () => _setStatus(_actor, managerId, ManagerStatus.revoked),
    'Đã thu hồi quyền truy cập.',
  );

  Future<void> changeProperty(String propertyId) => _run(
    () => _changeProperty(_actor, managerId, propertyId),
    'Đã đổi nhà trọ được phân công.',
  );

  Future<void> setProperties(Set<String> propertyIds) => _run(
    () => _changeProperties(_actor, managerId, propertyIds),
    'Đã cập nhật nhà trọ được phân công.',
  );
}
