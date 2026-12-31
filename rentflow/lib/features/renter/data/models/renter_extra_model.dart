import '../../domain/entities/renter_records.dart';

/// Profile details that the shared room inventory does not carry.
class RenterExtraModel {
  const RenterExtraModel({
    required this.email,
    required this.birthDate,
    required this.gender,
    required this.nationalId,
    required this.hometown,
    this.fullName,
    this.phone,
  });

  final String email;
  final DateTime? birthDate;
  final RenterGender? gender;
  final String nationalId;
  final String hometown;
  final String? fullName;
  final String? phone;
}
