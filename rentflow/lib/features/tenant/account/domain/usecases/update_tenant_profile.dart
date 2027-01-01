import '../entities/tenant_profile.dart';
import '../repositories/tenant_account_repository.dart';

class UpdateTenantProfile {
  const UpdateTenantProfile(this._repository);
  final TenantAccountRepository _repository;

  static final _phone = RegExp(r'^0\d{9}$');

  static String? validateName(String value) =>
      value.trim().isEmpty ? 'Vui lòng nhập họ và tên.' : null;

  static String? validatePhone(String value) {
    final digits = value.replaceAll(RegExp(r'[\s.]'), '');
    if (digits.isEmpty) return 'Vui lòng nhập số điện thoại.';
    return _phone.hasMatch(digits)
        ? null
        : 'Số điện thoại phải gồm 10 chữ số, bắt đầu bằng 0.';
  }

  Future<TenantProfile> call(TenantProfile profile) {
    final error =
        validateName(profile.fullName) ??
        validatePhone(profile.phone) ??
        (profile.birthDate?.isAfter(DateTime.now()) == true
            ? 'Ngày sinh không hợp lệ.'
            : null);
    if (error != null) throw TenantProfileException(error);
    return _repository.updateProfile(
      profile.copyWith(
        fullName: profile.fullName.trim(),
        phone: profile.phone.replaceAll(RegExp(r'[\s.]'), ''),
      ),
    );
  }
}
