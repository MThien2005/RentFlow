import '../../domain/entities/tenant_profile.dart';
import '../../domain/repositories/tenant_account_repository.dart';
import '../models/tenant_profile_model.dart';

/// In-memory profile store for the Tenant demo account (no Firebase).
class MockTenantAccountRepository implements TenantAccountRepository {
  final Map<String, TenantProfile> _profiles = {
    'demo-tenant': TenantProfile(
      userId: 'demo-tenant',
      fullName: 'Nguyễn Văn A',
      phone: '0932456789',
      email: 'nguyenvana@gmail.com',
      birthDate: DateTime(2004, 8, 15),
      gender: TenantGender.male,
      notificationsEnabled: true,
    ),
  };
  final Map<String, Map<String, Object?>> documents = {};

  @override
  Future<TenantProfile> getProfile(String userId) async {
    final profile = _profiles[userId];
    if (profile == null) {
      throw const TenantProfileException('Không tìm thấy hồ sơ người dùng.');
    }
    return profile;
  }

  @override
  Future<TenantProfile> updateProfile(TenantProfile profile) async {
    final current = await getProfile(profile.userId);
    final saved = current.copyWith(
      fullName: profile.fullName,
      phone: profile.phone,
      birthDate: profile.birthDate,
      gender: profile.gender,
      avatarPath: profile.avatarPath,
    );
    _profiles[profile.userId] = saved;
    documents[profile.userId] = TenantProfileModel.toMap(saved);
    return saved;
  }

  @override
  Future<TenantProfile> setNotificationsEnabled(
    String userId,
    bool enabled,
  ) async {
    final saved = (await getProfile(
      userId,
    )).copyWith(notificationsEnabled: enabled);
    _profiles[userId] = saved;
    return saved;
  }
}
