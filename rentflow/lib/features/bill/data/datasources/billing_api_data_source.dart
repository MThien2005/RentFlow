import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class BillingApiException implements Exception {
  const BillingApiException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// HTTP boundary for Owner billing writes that have moved to Hybrid Backend.
/// It never retries a failed request through Firestore.
class BillingApiDataSource {
  const BillingApiDataSource({
    required FirebaseAuth auth,
    required String baseUrl,
  }) : _auth = auth,
       _baseUrl = baseUrl;
  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<void> recordCashPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {
    await _request(
      'POST',
      '/api/billing/invoices/${Uri.encodeComponent(invoiceId)}/payments/cash',
      body: {
        'paymentId': paymentId,
        'amount': amount,
        'paidAt':
            '${paidAt.year.toString().padLeft(4, '0')}-${paidAt.month.toString().padLeft(2, '0')}-${paidAt.day.toString().padLeft(2, '0')}',
        'note': note,
      },
    );
  }

  Future<void> issueInvoice({
    required String invoiceId,
    required Map<String, dynamic> invoice,
    required List<Map<String, dynamic>> details,
  }) async {
    final payload = Map<String, dynamic>.from(invoice)
      ..remove('created_at')
      ..remove('updated_at')
      ..remove('tenant_user_id');
    final safeDetails = details
        .map(
          (detail) =>
              Map<String, dynamic>.from(detail)..remove('tenant_user_id'),
        )
        .toList(growable: false);
    await _request(
      'POST',
      '/api/billing/invoices',
      body: {
        'invoiceId': invoiceId,
        'propertyId': invoice['property_id'],
        'invoice': _jsonSafe(payload),
        'details': _jsonSafe(safeDetails),
      },
    );
  }

  static dynamic _jsonSafe(dynamic value) {
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    if (value is DateTime) return value.toUtc().toIso8601String();
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', _jsonSafe(item)));
    }
    if (value is Iterable) return value.map(_jsonSafe).toList(growable: false);
    return value;
  }

  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {
    await _request(
      'DELETE',
      '/api/billing/invoices/${Uri.encodeComponent(invoiceId)}',
      body: {'reason': reason},
    );
  }

  Future<void> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        !{'http', 'https'}.contains(base.scheme)) {
      throw const BillingApiException(
        'Chưa cấu hình Hybrid Backend.',
        code: 'API_BASE_URL_MISSING',
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const BillingApiException(
        'Vui lòng đăng nhập lại.',
        code: 'AUTH_REQUIRED',
      );
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const BillingApiException(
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
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));
      final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const BillingApiException(
          'Backend trả về dữ liệu không hợp lệ.',
          code: 'API_RESPONSE_INVALID',
        );
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        final error = decoded['error'];
        throw BillingApiException(
          error is Map<String, dynamic>
              ? error['message'] as String? ??
                    'Backend từ chối thao tác hóa đơn.'
              : 'Backend từ chối thao tác hóa đơn.',
          code: error is Map<String, dynamic> ? error['code'] as String? : null,
        );
      }
    } on BillingApiException {
      rethrow;
    } on SocketException {
      throw const BillingApiException(
        'Không kết nối được Backend. Chưa có thay đổi nào được xác nhận.',
        code: 'API_UNREACHABLE',
      );
    } on TimeoutException {
      throw const BillingApiException(
        'Backend phản hồi quá lâu. Tải lại hóa đơn để xác minh trước khi thử lại.',
        code: 'API_TIMEOUT',
      );
    } on FormatException {
      throw const BillingApiException(
        'Backend trả về dữ liệu không đọc được.',
        code: 'API_RESPONSE_INVALID',
      );
    } finally {
      client.close(force: true);
    }
  }
}
