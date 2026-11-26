import '../entities/tenant_profile.dart';
import '../repositories/tenant_account_repository.dart';

class SetTenantNotifications {
  const SetTenantNotifications(this._repository);
  final TenantAccountRepository _repository;

  Future<TenantProfile> call(String userId, bool enabled) =>
      _repository.setNotificationsEnabled(userId, enabled);
}
