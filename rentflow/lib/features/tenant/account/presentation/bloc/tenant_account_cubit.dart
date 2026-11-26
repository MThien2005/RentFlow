import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_profile.dart';
import '../../domain/usecases/get_tenant_profile.dart';
import '../../domain/usecases/set_tenant_notifications.dart';
import '../../domain/usecases/update_tenant_profile.dart';

enum TenantAccountStatus { loading, ready, saving, saved, failure }

class TenantAccountState {
  const TenantAccountState({
    this.status = TenantAccountStatus.loading,
    this.profile,
    this.message,
  });

  final TenantAccountStatus status;
  final TenantProfile? profile;

  /// Error text for [TenantAccountStatus.failure].
  final String? message;
}

class TenantAccountCubit extends Cubit<TenantAccountState> {
  TenantAccountCubit(this._get, this._update, this._setNotifications)
    : super(const TenantAccountState());

  final GetTenantProfile _get;
  final UpdateTenantProfile _update;
  final SetTenantNotifications _setNotifications;

  Future<void> load(String userId) async {
    try {
      final profile = await _get(userId);
      if (!isClosed) {
        emit(
          TenantAccountState(
            status: TenantAccountStatus.ready,
            profile: profile,
          ),
        );
      }
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) {
        emit(
          TenantAccountState(
            status: TenantAccountStatus.failure,
            message: _message(error, 'Không thể tải hồ sơ.'),
          ),
        );
      }
    }
  }

  Future<void> save(TenantProfile profile) async {
    if (state.status == TenantAccountStatus.saving) return;
    emit(
      TenantAccountState(
        status: TenantAccountStatus.saving,
        profile: state.profile,
      ),
    );
    try {
      final saved = await _update(profile);
      if (!isClosed) {
        emit(
          TenantAccountState(status: TenantAccountStatus.saved, profile: saved),
        );
      }
    } catch (error, stackTrace) {
      if (error is! TenantProfileException) addError(error, stackTrace);
      if (!isClosed) {
        emit(
          TenantAccountState(
            status: TenantAccountStatus.failure,
            profile: state.profile,
            message: _message(
              error,
              'Không thể lưu thay đổi. Vui lòng thử lại.',
            ),
          ),
        );
      }
    }
  }

  Future<void> setNotifications(bool enabled) async {
    final profile = state.profile;
    if (profile == null) return;
    try {
      final saved = await _setNotifications(profile.userId, enabled);
      if (!isClosed) {
        emit(
          TenantAccountState(status: TenantAccountStatus.ready, profile: saved),
        );
      }
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) {
        emit(
          TenantAccountState(
            status: TenantAccountStatus.failure,
            profile: profile,
            message: 'Không thể cập nhật thông báo.',
          ),
        );
      }
    }
  }

  static String _message(Object error, String fallback) =>
      error is TenantProfileException ? error.message : fallback;
}
