import '../../domain/entities/tenant_profile.dart';

/// Shapes a profile as a user document, ready for Firestore.
class TenantProfileModel {
  const TenantProfileModel._();

  static Map<String, Object?> toMap(TenantProfile profile) => {
    'full_name': profile.fullName,
    'phone_number': profile.phone,
    'date_of_birth': profile.birthDate,
    'gender': profile.gender == TenantGender.male ? 'male' : 'female',
    'avatar_url': profile.avatarPath,
  };
}
