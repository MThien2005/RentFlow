import '../../domain/entities/tenant_profile.dart';

/// Shapes a profile as a user document, ready for Firestore.
class TenantProfileModel {
  const TenantProfileModel._();

  static Map<String, Object?> toMap(TenantProfile profile) => {
    'full_name': profile.fullName,
    'phone_number': profile.phone,
    if (profile.birthDate case final birthDate?) 'date_of_birth': birthDate,
    if (profile.gender case final gender?)
      'gender': gender == TenantGender.male ? 'male' : 'female',
    if (profile.avatarPath case final avatarPath?) 'avatar_url': avatarPath,
  };
}
