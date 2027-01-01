import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' as http_parser;

import '../../domain/entities/generated_contract_pdf.dart';

class ContractDocumentApiDataSource {
  ContractDocumentApiDataSource({required this.auth, required this.baseUrl});

  final FirebaseAuth auth;
  final String baseUrl;

  Future<GeneratedContractPdf> generate({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides = const {},
  }) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Vui lòng đăng nhập lại.');
    }
    if (baseUrl.isEmpty) {
      throw StateError(
        'API tạo hợp đồng PDF chưa được cấu hình cho môi trường này.',
      );
    }
    final uri = Uri.parse(baseUrl).resolve(
      'api/contracts/${Uri.encodeComponent(contractId)}/documents/generate',
    );
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Không thể xác minh phiên đăng nhập.');
    }
    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(
        http.MultipartFile.fromBytes(
          'template',
          templateBytes,
          filename: 'contract-template.pdf',
          contentType: http_parser.MediaType('application', 'pdf'),
        ),
      );
    if (overrides.isNotEmpty) {
      request.fields['overrides'] = jsonEncode(overrides);
    }
    final streamed = await request.send().timeout(const Duration(seconds: 55));
    final response = await http.Response.fromStream(
      streamed,
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 ||
        !(response.headers['content-type'] ?? '').contains('application/pdf')) {
      throw StateError(_errorMessage(response));
    }
    return GeneratedContractPdf(
      bytes: response.bodyBytes,
      pageCount:
          int.tryParse(response.headers['x-rentflow-pdf-pages'] ?? '') ?? 0,
      filledFields: _decodeHeaderList(
        response.headers['x-rentflow-pdf-filled-fields'],
      ),
      reviewFields: _decodeHeaderList(
        response.headers['x-rentflow-pdf-review-fields'],
      ),
      fieldStatuses: _decodeHeaderMap(
        response.headers['x-rentflow-pdf-field-statuses'],
      ),
    );
  }

  String _errorMessage(http.Response response) {
    try {
      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final error = json['error'];
      if (error is Map && error['message'] is String) {
        return error['message'] as String;
      }
    } catch (_) {
      // Do not echo arbitrary server response bodies into the UI.
    }
    return switch (response.statusCode) {
      401 => 'Phiên đăng nhập đã hết hiệu lực. Vui lòng đăng nhập lại.',
      403 => 'Chỉ Owner của hợp đồng mới được tạo tài liệu.',
      404 => 'Không tìm thấy hợp đồng trong tài khoản Owner.',
      413 => 'PDF vượt dung lượng cho phép 2 MB.',
      415 || 422 => 'Mẫu PDF không hợp lệ hoặc chưa được hỗ trợ.',
      503 => 'Dịch vụ tạo PDF chưa sẵn sàng.',
      _ => 'Không thể tạo PDF hợp đồng. Vui lòng thử lại.',
    };
  }

  List<String> _decodeHeaderList(String? value) {
    if (value == null || value.isEmpty) return const [];
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(value)));
      final json = jsonDecode(decoded);
      if (json is List) {
        return json.whereType<String>().toList(growable: false);
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }

  Map<String, String> _decodeHeaderMap(String? value) {
    if (value == null || value.isEmpty) return const {};
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(value)));
      final json = jsonDecode(decoded);
      if (json is Map) {
        return Map<String, String>.unmodifiable({
          for (final entry in json.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
        });
      }
    } catch (_) {
      return const {};
    }
    return const {};
  }
}
