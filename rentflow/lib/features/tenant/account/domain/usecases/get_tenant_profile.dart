import '../entities/tenant_profile.dart';
import '../repositories/tenant_account_repository.dart';

class GetTenantProfile {
  const GetTenantProfile(this._repository);
  final TenantAccountRepository _repository;

  Future<TenantProfile> call(String userId) => _repository.getProfile(userId);
}
