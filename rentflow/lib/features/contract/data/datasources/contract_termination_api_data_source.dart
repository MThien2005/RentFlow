import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/contract_termination_preview.dart';
import '../../domain/entities/contract_deletion_preview.dart';
import '../../domain/entities/owner_contract.dart';

class ContractTerminationApiException implements Exception {
  const ContractTerminationApiException(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

class ContractTerminationApiDataSource {
  ContractTerminationApiDataSource({
    required FirebaseAuth auth,
    required String baseUrl,
  }) : _auth = auth,
       _baseUrl = baseUrl;

  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<ContractTerminationPreview> getPreview(String contractId) async {
    final data = await _request(
      'GET',
      '/api/contracts/${Uri.encodeComponent(contractId)}/termination-preview',
    );
    final blockers = (data['blockers'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => ContractTerminationBlocker(
            code: item['code'] as String? ?? 'BLOCKED',
            message:
                item['message'] as String? ??
                'Không thể xác minh điều kiện thanh lý.',
          ),
        )
        .toList(growable: false);
    final invoices = (data['invoices'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => ContractTerminationInvoicePreview(
            id: item['id'] as String? ?? '',
            period: item['period'] as String? ?? '',
            type: item['type'] as String? ?? 'REGULAR',
            status: item['status'] as String? ?? '',
            totalAmount: _integer(item['totalAmount']),
            paidAmount: _integer(item['paidAmount']),
            remainingAmount: _integer(item['remainingAmount']),
          ),
        )
        .toList(growable: false);
    final contract = data['contract'];
    if (contract is! Map<String, dynamic> ||
        contract['id'] != contractId ||
        data['canTerminate'] is! bool) {
      throw const ContractTerminationApiException(
        'Backend trả về dữ liệu kiểm tra thanh lý không hợp lệ.',
        code: 'PREVIEW_RESPONSE_INVALID',
      );
    }
    return ContractTerminationPreview(
      contractId: contractId,
      canTerminate: data['canTerminate'] as bool,
      blockers: blockers,
      invoices: invoices,
    );
  }

  Future<void> terminate(ContractTerminationDraft draft) async {
    await _request(
      'POST',
      '/api/contracts/${Uri.encodeComponent(draft.contractId)}/terminate',
      body: {
        'moveOutDate': _dateOnly(draft.actualEndDate),
        'reason': draft.reason,
        'note': draft.note,
        'depositReceivedAmount': draft.depositReceivedAmount,
        'depositDeductionAmount': draft.depositDeductionAmount,
        'depositDeductionReason': draft.depositDeductionReason,
        'depositRefundConfirmed': draft.depositRefundConfirmed,
        'settlementNote': draft.settlementNote,
        'finalInvoiceDecision': draft.finalInvoiceDecision,
        'finalInvoiceId': draft.finalInvoiceId,
      },
    );
  }

  Future<void> updateTerms(ContractTermsDraft draft) async {
    final data = await _request(
      'PATCH',
      '/api/contracts/${Uri.encodeComponent(draft.contractId)}/terms',
      body: {
        'endDate': _dateOnly(draft.endDate),
        'monthlyRent': draft.monthlyRent,
        'note': draft.note,
        'expected': {
          'endDate': _dateOnly(draft.expectedEndDate),
          'monthlyRent': draft.expectedMonthlyRent,
          'note': draft.expectedNote,
        },
      },
    );
    if (data['contractId'] != draft.contractId) {
      throw const ContractTerminationApiException(
        'Backend trả về hợp đồng đã chỉnh sửa không hợp lệ.',
        code: 'CONTRACT_UPDATE_RESPONSE_INVALID',
      );
    }
  }

  Future<ContractDeletionPreview> getDeletionPreview(String contractId) async {
    final data = await _request(
      'GET',
      '/api/contracts/${Uri.encodeComponent(contractId)}/deletion-preview',
    );
    final contract = data['contract'];
    if (contract is! Map<String, dynamic> ||
        contract['id'] != contractId ||
        data['canDelete'] is! bool ||
        data['action'] is! String) {
      throw const ContractTerminationApiException(
        'Backend trả về thông tin xóa hợp đồng không hợp lệ.',
        code: 'DELETE_PREVIEW_INVALID',
      );
    }
    return ContractDeletionPreview(
      canDelete: data['canDelete'] as bool,
      action: data['action'] as String,
      status: contract['status'] as String? ?? '',
      roomId: contract['roomId'] as String? ?? '',
      tenantId: contract['tenantId'] as String? ?? '',
      endDate: DateTime.tryParse(contract['endDate'] as String? ?? ''),
      reason: contract['terminationReason'] as String? ?? '',
      hasHistory: data['hasHistory'] as bool? ?? false,
      blockers: (data['blockers'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }

  Future<String> deleteOrArchive(String contractId, String reason) async {
    final data = await _request(
      'POST',
      '/api/contracts/${Uri.encodeComponent(contractId)}/delete',
      body: {'reason': reason},
    );
    final action = data['action'];
    if (action != 'DELETED' && action != 'ARCHIVED') {
      throw const ContractTerminationApiException(
        'Backend trả về kết quả xóa hợp đồng không hợp lệ.',
        code: 'DELETE_RESPONSE_INVALID',
      );
    }
    return action as String;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme)) {
      throw const ContractTerminationApiException(
        'Chưa cấu hình địa chỉ Hybrid Backend cho môi trường này.',
        code: 'API_BASE_URL_MISSING',
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const ContractTerminationApiException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        code: 'AUTH_REQUIRED',
      );
    }
    String? token;
    try {
      token = await user.getIdToken();
    } on FirebaseAuthException {
      throw const ContractTerminationApiException(
        'Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.',
        code: 'AUTH_SESSION_INVALID',
      );
    }
    if (token == null || token.isEmpty) {
      throw const ContractTerminationApiException(
        'Không thể xác thực phiên đăng nhập với Backend.',
        code: 'AUTH_TOKEN_MISSING',
      );
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      var result = await _send(client, method, path, token, body);
      if (method == 'GET' &&
          result.statusCode == HttpStatus.unauthorized &&
          _errorCode(result.payload) == 'AUTH_TOKEN_INVALID') {
        try {
          token = await user.getIdToken(true) ?? '';
        } on FirebaseAuthException {
          throw const ContractTerminationApiException(
            'Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.',
            code: 'AUTH_SESSION_INVALID',
          );
        }
        if (token.isEmpty) {
          throw const ContractTerminationApiException(
            'Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.',
            code: 'AUTH_SESSION_INVALID',
          );
        }
        // A single forced refresh is safe for GET preview requests. Never
        // retry mutations because the server may have committed them already.
        result = await _send(client, method, path, token, body);
      }

      final response = result;
      final decoded = response.payload;
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        final error = decoded['error'];
        final code = _errorCode(decoded);
        if (code == 'AUTH_TOKEN_INVALID') {
          throw const ContractTerminationApiException(
            'Phiên đăng nhập đã hết hiệu lực hoặc bị thu hồi. Vui lòng đăng nhập lại.',
            code: 'AUTH_SESSION_INVALID',
          );
        }
        throw ContractTerminationApiException(
          error is Map<String, dynamic>
              ? error['message'] as String? ??
                    'Backend từ chối yêu cầu thanh lý.'
              : 'Backend từ chối yêu cầu thanh lý.',
          code: code,
        );
      }
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) {
        throw const ContractTerminationApiException(
          'Backend trả về dữ liệu không hợp lệ.',
          code: 'API_RESPONSE_INVALID',
        );
      }
      return data;
    } on ContractTerminationApiException {
      rethrow;
    } on FirebaseAuthException {
      throw const ContractTerminationApiException(
        'Không thể làm mới phiên đăng nhập. Vui lòng đăng nhập lại.',
        code: 'AUTH_SESSION_INVALID',
      );
    } on SocketException {
      throw const ContractTerminationApiException(
        'Không kết nối được Hybrid Backend. Hợp đồng chưa được thanh lý.',
        code: 'API_UNREACHABLE',
      );
    } on HttpException {
      throw const ContractTerminationApiException(
        'Kết nối Hybrid Backend bị gián đoạn. Hãy kiểm tra lại trạng thái hợp đồng.',
        code: 'API_CONNECTION_FAILED',
      );
    } on FormatException {
      throw const ContractTerminationApiException(
        'Backend trả về dữ liệu không đọc được.',
        code: 'API_RESPONSE_INVALID',
      );
    } on TimeoutException {
      throw const ContractTerminationApiException(
        'Backend phản hồi quá lâu. Hãy tải lại trạng thái hợp đồng trước khi thử lại.',
        code: 'API_TIMEOUT',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<_ApiResponse> _send(
    HttpClient client,
    String method,
    String path,
    String token,
    Map<String, dynamic>? body,
  ) async {
    final request = await client
        .openUrl(method, Uri.parse(_baseUrl).resolve(path))
        .timeout(const Duration(seconds: 12));
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close().timeout(const Duration(seconds: 30));
    final text = await utf8.decoder
        .bind(response)
        .join()
        .timeout(const Duration(seconds: 8));
    final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const ContractTerminationApiException(
        'Backend trả về phản hồi không hợp lệ.',
        code: 'API_RESPONSE_INVALID',
      );
    }
    return _ApiResponse(response.statusCode, decoded);
  }

  static String? _errorCode(Map<String, dynamic> payload) {
    final error = payload['error'];
    return error is Map<String, dynamic> ? error['code'] as String? : null;
  }

  static int _integer(Object? value) => value is int ? value : -1;

  static String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

class _ApiResponse {
  const _ApiResponse(this.statusCode, this.payload);
  final int statusCode;
  final Map<String, dynamic> payload;
}
