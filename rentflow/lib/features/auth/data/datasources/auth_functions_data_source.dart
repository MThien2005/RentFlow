import 'package:cloud_functions/cloud_functions.dart';

class AuthFunctionsDataSource {
  AuthFunctionsDataSource(this._functions);

  final FirebaseFunctions _functions;

  Future<void> registerOwner(String fullName, String phoneNumber) =>
      _register('registerOwner', fullName, phoneNumber);

  Future<void> registerTenant(String fullName, String phoneNumber) =>
      _register('registerTenant', fullName, phoneNumber);

  Future<void> _register(
    String name,
    String fullName,
    String phoneNumber,
  ) async {
    await _functions.httpsCallable(name).call({
      'fullName': fullName,
      'phoneNumber': phoneNumber,
    });
  }

  Future<Map<Object?, Object?>> getMyProfile() async {
    final result = await _functions.httpsCallable('getMyProfile').call();
    final data = result.data;
    if (data is! Map<Object?, Object?>) {
      throw const FormatException('Hồ sơ trả về không hợp lệ.');
    }
    return data;
  }
}
