import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

class LifecycleApiException implements Exception {
  const LifecycleApiException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// Authenticated Backend boundary for destructive operations. It intentionally
/// has no Firebase write fallback.
class LifecycleApiDataSource {
  const LifecycleApiDataSource({
    required FirebaseAuth auth,
    required String baseUrl,
  }) : _auth = auth,
       _baseUrl = baseUrl;
  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<String> deleteProperty(String id) => _request(
    'DELETE',
    '/api/lifecycle/properties/${Uri.encodeComponent(id)}',
  );
  Future<String> deleteRoom(String id) =>
      _request('DELETE', '/api/lifecycle/rooms/${Uri.encodeComponent(id)}');
  Future<String> archiveRoom(String id) => _request(
    'POST',
    '/api/lifecycle/rooms/${Uri.encodeComponent(id)}/archive',
  );

  Future<String> removeOrArchiveTenant(String id) =>
      _request('DELETE', '/api/lifecycle/tenants/${Uri.encodeComponent(id)}');

  Future<String> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) => _request(
    'DELETE',
    '/api/lifecycle/properties/${Uri.encodeComponent(propertyId)}/utility-readings/${Uri.encodeComponent(readingId)}',
  );

  Future<String> removeOrArchiveService(String id) =>
      _request('DELETE', '/api/lifecycle/services/${Uri.encodeComponent(id)}');

  Future<String> hideNotification(String id) => _request(
    'DELETE',
    '/api/lifecycle/notifications/${Uri.encodeComponent(id)}',
  );

  Future<String> removeOrArchiveUtilityRate({
    required String propertyId,
    required String rateId,
  }) => _request(
    'DELETE',
    '/api/lifecycle/properties/${Uri.encodeComponent(propertyId)}/utility-rates/${Uri.encodeComponent(rateId)}',
  );

  Future<String> cancelMaintenanceRequest(String id) => _request(
    'POST',
    '/api/lifecycle/maintenance/${Uri.encodeComponent(id)}/cancel',
  );

  Future<String> _request(String method, String path) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        !{'http', 'https'}.contains(base.scheme)) {
      throw const LifecycleApiException(
        'Chưa cấu hình Hybrid Backend.',
        code: 'API_BASE_URL_MISSING',
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const LifecycleApiException(
        'Vui lòng đăng nhập lại.',
        code: 'AUTH_REQUIRED',
      );
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const LifecycleApiException(
        'Không xác thực được phiên đăng nhập.',
        code: 'AUTH_TOKEN_MISSING',
      );
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .openUrl(method, base.resolve(path))
          .timeout(const Duration(seconds: 12));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));
      final decoded = body.isEmpty ? <String, dynamic>{} : jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const LifecycleApiException(
          'Backend trả về dữ liệu không hợp lệ.',
          code: 'API_RESPONSE_INVALID',
        );
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        final error = decoded['error'];
        throw LifecycleApiException(
          error is Map<String, dynamic>
              ? error['message'] as String? ?? 'Backend từ chối thao tác.'
              : 'Backend từ chối thao tác.',
          code: error is Map<String, dynamic> ? error['code'] as String? : null,
        );
      }
      final data = decoded['data'];
      if (data is! Map<String, dynamic> || data['action'] is! String) {
        throw const LifecycleApiException(
          'Backend trả về kết quả không hợp lệ.',
          code: 'API_RESPONSE_INVALID',
        );
      }
      return data['action'] as String;
    } on LifecycleApiException {
      rethrow;
    } on SocketException {
      throw const LifecycleApiException(
        'Không kết nối được Backend. Chưa có thay đổi nào được xác nhận.',
        code: 'API_UNREACHABLE',
      );
    } on TimeoutException {
      throw const LifecycleApiException(
        'Backend phản hồi quá lâu. Tải lại dữ liệu để xác minh trước khi thử lại.',
        code: 'API_TIMEOUT',
      );
    } on FormatException {
      throw const LifecycleApiException(
        'Backend trả về dữ liệu không đọc được.',
        code: 'API_RESPONSE_INVALID',
      );
    } finally {
      client.close(force: true);
    }
  }
}
