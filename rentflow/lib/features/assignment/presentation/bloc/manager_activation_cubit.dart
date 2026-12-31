import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/activate_manager_account.dart';

class ManagerActivationState {
  const ManagerActivationState({
    this.busy = false,
    this.emailSent = false,
    this.activated = false,
    this.error,
    this.message,
  });

  final bool busy;
  final bool emailSent;
  final bool activated;
  final String? error;
  final String? message;

  ManagerActivationState copyWith({
    bool? busy,
    bool? emailSent,
    bool? activated,
    String? error,
    String? message,
    bool clearError = false,
    bool clearMessage = false,
  }) => ManagerActivationState(
    busy: busy ?? this.busy,
    emailSent: emailSent ?? this.emailSent,
    activated: activated ?? this.activated,
    error: clearError ? null : error ?? this.error,
    message: clearMessage ? null : message ?? this.message,
  );
}

class ManagerActivationCubit extends Cubit<ManagerActivationState> {
  ManagerActivationCubit(this._activate)
    : super(const ManagerActivationState());

  final ActivateManagerAccount _activate;

  Future<void> begin({required String email, required String password}) async {
    if (state.busy || isClosed) return;
    emit(state.copyWith(busy: true, clearError: true, clearMessage: true));
    try {
      await _activate.begin(email: email, password: password);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          emailSent: true,
          message:
              'Đã gửi email xác minh. Hãy xác minh đúng email được mời, quay lại đây và hoàn tất kích hoạt.',
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: '$error'));
    }
  }

  Future<void> complete(String code) async {
    if (state.busy || isClosed) return;
    emit(state.copyWith(busy: true, clearError: true, clearMessage: true));
    try {
      await _activate.complete(code);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          activated: true,
          message: 'Tài khoản đã được kích hoạt. Hãy đăng nhập để tiếp tục.',
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: '$error'));
    }
  }
}
