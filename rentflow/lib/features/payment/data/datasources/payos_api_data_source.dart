import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class PayosApiException implements Exception {
  const PayosApiException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

class PayosApiDataSource {
  PayosApiDataSource({
    required FirebaseAuth auth,
    required String baseUrl,
    http.Client? client,
  }) : _auth = auth,
       _baseUrl = baseUrl,
       _client = client ?? http.Client();

  final FirebaseAuth _auth;
  final String _baseUrl;
  final http.Client _client;

  Future<Map<String, dynamic>> getOwnerChannel() =>
      _request('GET', '/api/payments/owner-channel');

  Future<Map<String, dynamic>> connect({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) => _request(
    'PUT',
    '/api/payments/owner-channel',
    body: {'clientId': clientId, 'apiKey': apiKey, 'checksumKey': checksumKey},
  );

  Future<Map<String, dynamic>> setEnabled(bool enabled) => _request(
    'PATCH',
    '/api/payments/owner-channel',
    body: {'enabled': enabled},
  );

  Future<void> disconnect() async {
    await _request('DELETE', '/api/payments/owner-channel');
  }

  Future<Map<String, dynamic>> createCheckout(String invoiceId) => _request(
    'POST',
    '/api/payments/invoices/${Uri.encodeComponent(invoiceId)}/checkout',
  );

  Future<Map<String, dynamic>> paymentStatus(String invoiceId) => _request(
    'GET',
    '/api/payments/invoices/${Uri.encodeComponent(invoiceId)}/status',
  );

  Future<Map<String, dynamic>> cancelCheckout(String invoiceId) => _request(
    'POST',
    '/api/payments/invoices/${Uri.encodeComponent(invoiceId)}/cancel-checkout',
  );

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final base = Uri.tryParse(_baseUrl);
    const localHosts = {'localhost', '127.0.0.1', '10.0.2.2'};
    if (base == null ||
        !base.hasAuthority ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !(base.scheme == 'https' ||
            (base.scheme == 'http' && localHosts.contains(base.host)))) {
      throw const PayosApiException(
        'Chưa cấu hình Backend thanh toán.',
        code: 'API_BASE_URL_MISSING',
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const PayosApiException(
        'Vui lòng đăng nhập lại.',
        code: 'AUTH_REQUIRED',
      );
    }
    final safeToRetry = method == 'GET';
    for (var attempt = 0; attempt < (safeToRetry ? 2 : 1); attempt++) {
      final token = await user.getIdToken(attempt == 1);
      if (token == null || token.isEmpty) {
        throw const PayosApiException(
          'Không xác thực được phiên đăng nhập.',
          code: 'AUTH_TOKEN_MISSING',
        );
      }
      try {
        final response = await _client
            .send(
              http.Request(method, base.resolve(path))
                ..headers['authorization'] = 'Bearer $token'
                ..headers['accept'] = 'application/json'
                ..headers['content-type'] = 'application/json'
                ..body = body == null ? '' : jsonEncode(body),
            )
            .timeout(const Duration(seconds: 25));
        final text = await response.stream.bytesToString().timeout(
          const Duration(seconds: 8),
        );
        final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        if (decoded is! Map<String, dynamic>) {
          throw const PayosApiException(
            'Backend trả về dữ liệu không hợp lệ.',
            code: 'API_RESPONSE_INVALID',
          );
        }
        if (response.statusCode == 401 && safeToRetry && attempt == 0) continue;
        if (response.statusCode < 200 ||
            response.statusCode >= 300 ||
            decoded['success'] != true) {
          final error = decoded['error'];
          throw PayosApiException(
            error is Map<String, dynamic>
                ? error['message'] as String? ??
                      'Backend từ chối thao tác thanh toán.'
                : 'Backend từ chối thao tác thanh toán.',
            code: error is Map<String, dynamic>
                ? error['code'] as String?
                : null,
          );
        }
        final data = decoded['data'];
        if (data is! Map<String, dynamic>) {
          throw const PayosApiException(
            'Backend trả về dữ liệu thanh toán không hợp lệ.',
            code: 'API_RESPONSE_INVALID',
          );
        }
        return data;
      } on PayosApiException {
        rethrow;
      } on TimeoutException {
        throw const PayosApiException(
          'Backend phản hồi quá lâu. Hãy kiểm tra trạng thái trước khi thao tác lại.',
          code: 'API_TIMEOUT',
        );
      } on http.ClientException {
        throw const PayosApiException(
          'Không kết nối được Backend thanh toán.',
          code: 'API_UNREACHABLE',
        );
      } on FormatException {
        throw const PayosApiException(
          'Backend trả về dữ liệu không đọc được.',
          code: 'API_RESPONSE_INVALID',
        );
      }
    }
    throw const PayosApiException(
      'Phiên đăng nhập hết hiệu lực. Vui lòng đăng nhập lại.',
      code: 'AUTH_TOKEN_INVALID',
    );
  }

  void close() => _client.close();
}
