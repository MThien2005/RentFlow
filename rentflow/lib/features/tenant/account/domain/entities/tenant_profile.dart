enum TenantGender { male, female }

class TenantProfile {
  const TenantProfile({
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.birthDate,
    required this.gender,
    required this.notificationsEnabled,
    this.avatarPath,
  });

  final String userId;
  final String fullName;
  final String phone;
  final String email;
  final DateTime birthDate;
  final TenantGender gender;
  final bool notificationsEnabled;
  final String? avatarPath;

  TenantProfile copyWith({
    String? fullName,
    String? phone,
    DateTime? birthDate,
    TenantGender? gender,
    bool? notificationsEnabled,
    String? avatarPath,
  }) => TenantProfile(
    userId: userId,
    fullName: fullName ?? this.fullName,
    phone: phone ?? this.phone,
    email: email,
    birthDate: birthDate ?? this.birthDate,
    gender: gender ?? this.gender,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    avatarPath: avatarPath ?? this.avatarPath,
  );
}

class TenantProfileException implements Exception {
  const TenantProfileException(this.message);
  final String message;
}
