import '../entities/renter_records.dart';
import '../repositories/renter_repository.dart';

class SaveRenter {
  const SaveRenter(this._repository);

  final RenterRepository _repository;

  static final _phonePattern = RegExp(r'^0\d{9}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? validateName(String value) =>
      value.trim().length < 2 ? 'Vui lòng nhập họ và tên.' : null;

  static String? validatePhone(String value) =>
      _phonePattern.hasMatch(value.replaceAll(RegExp(r'\s'), ''))
      ? null
      : 'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.';

  static String? validateEmail(String value) =>
      value.trim().isEmpty || _emailPattern.hasMatch(value.trim())
      ? null
      : 'Email chưa hợp lệ.';

  static String? validateNationalId(String value) =>
      value.trim().isEmpty || RegExp(r'^\d{12}$').hasMatch(value.trim())
      ? null
      : 'CCCD gồm đúng 12 chữ số.';

  static String? validateHometown(String value) =>
      value.trim().isNotEmpty && value.trim().length < 2
      ? 'Quê quán cần ít nhất 2 ký tự.'
      : null;

  static String? validateBirthDate(DateTime? value) {
    if (value == null) return null;
    if (value.isAfter(DateTime.now())) return 'Ngày sinh không hợp lệ.';
    return null;
  }

  /// Creates a renter when [renterId] is null, otherwise updates the profile.
  Future<String> call(RenterDraft draft, {String? renterId}) async {
    final error =
        validateName(draft.fullName) ??
        validatePhone(draft.phone) ??
        validateEmail(draft.email) ??
        validateBirthDate(draft.birthDate) ??
        validateNationalId(draft.nationalId) ??
        validateHometown(draft.hometown);
    if (error != null) throw RenterException(error);
    if (renterId != null) {
      await _repository.updateRenter(renterId, draft);
      return renterId;
    }
    if (draft.roomId == null) {
      throw const RenterException('Vui lòng chọn phòng trống.');
    }
    if (draft.depositVnd < 0) {
      throw const RenterException('Tiền đặt cọc không hợp lệ.');
    }
    return _repository.addRenter(draft);
  }
}
