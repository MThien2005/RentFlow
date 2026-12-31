import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/account/domain/entities/tenant_profile.dart';
import 'package:rentflow/features/tenant/account/domain/repositories/tenant_account_repository.dart';
import 'package:rentflow/features/tenant/account/domain/usecases/update_tenant_profile.dart';

class _TenantAccountRepository implements TenantAccountRepository {
  TenantProfile? saved;

  @override
  Future<TenantProfile> getProfile(String userId) => throw UnimplementedError();

  @override
  Future<TenantProfile> updateProfile(TenantProfile profile) async {
    saved = profile;
    return profile;
  }

  @override
  Future<TenantProfile> setNotificationsEnabled(String userId, bool enabled) =>
      throw UnimplementedError();
}

void main() {
  test(
    'saves account fields without requiring unavailable profile metadata',
    () async {
      final repository = _TenantAccountRepository();
      const profile = TenantProfile(
        userId: 'user-document',
        fullName: '  Tenant Name ',
        phone: '090 123 4567',
        email: 'tenant@example.invalid',
        notificationsEnabled: null,
        extendedFieldsEditable: false,
        avatarEditable: false,
      );

      final saved = await UpdateTenantProfile(repository)(profile);

      expect(saved.fullName, 'Tenant Name');
      expect(saved.phone, '0901234567');
      expect(saved.birthDate, isNull);
      expect(saved.gender, isNull);
      expect(repository.saved, saved);
    },
  );
}
