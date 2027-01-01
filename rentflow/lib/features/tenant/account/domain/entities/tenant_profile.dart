enum TenantGender { male, female }

class TenantProfile {
  const TenantProfile({
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.email,
    this.birthDate,
    this.gender,
    this.birthDateConflict = false,
    this.genderConflict = false,
    required this.notificationsEnabled,
    this.avatarPath,
    this.extendedFieldsEditable = true,
    this.avatarEditable = true,
  });

  final String userId;
  final String fullName;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final TenantGender? gender;
  final bool birthDateConflict;
  final bool genderConflict;
  final bool? notificationsEnabled;
  final String? avatarPath;
  final bool extendedFieldsEditable;
  final bool avatarEditable;

  TenantProfile copyWith({
    String? fullName,
    String? phone,
    DateTime? birthDate,
    TenantGender? gender,
    bool? birthDateConflict,
    bool? genderConflict,
    bool? notificationsEnabled,
    String? avatarPath,
    bool? extendedFieldsEditable,
    bool? avatarEditable,
  }) => TenantProfile(
    userId: userId,
    fullName: fullName ?? this.fullName,
    phone: phone ?? this.phone,
    email: email,
    birthDate: birthDate ?? this.birthDate,
    gender: gender ?? this.gender,
    birthDateConflict: birthDateConflict ?? this.birthDateConflict,
    genderConflict: genderConflict ?? this.genderConflict,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    avatarPath: avatarPath ?? this.avatarPath,
    extendedFieldsEditable:
        extendedFieldsEditable ?? this.extendedFieldsEditable,
    avatarEditable: avatarEditable ?? this.avatarEditable,
  );
}

class TenantProfileException implements Exception {
  const TenantProfileException(this.message);
  final String message;
}
