import '../entities/tenant_profile.dart';

abstract interface class TenantAccountRepository {
  Future<TenantProfile> getProfile(String userId);

  /// Persists the editable fields. The e-mail is owned by authentication and
  /// is never changed here.
  Future<TenantProfile> updateProfile(TenantProfile profile);

  Future<TenantProfile> setNotificationsEnabled(String userId, bool enabled);
}
