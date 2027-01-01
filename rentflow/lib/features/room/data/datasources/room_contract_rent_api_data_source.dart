import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

class RoomContractRentApiDataSource {
  const RoomContractRentApiDataSource({
    required FirebaseAuth auth,
    required String baseUrl,
  }) : _auth = auth,
       _baseUrl = baseUrl;

  final FirebaseAuth _auth;
  final String _baseUrl;

  Future<Map<String, int>> getActiveRoomRents(String propertyId) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        !{'http', 'https'}.contains(base.scheme)) {
      throw const RoomContractRentApiException(
        'Chưa cấu hình Backend hợp đồng.',
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const RoomContractRentApiException('Vui lòng đăng nhập lại.');
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const RoomContractRentApiException(
        'Không xác thực được phiên đăng nhập.',
      );
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = base.resolve(
        '/api/contracts/properties/${Uri.encodeComponent(propertyId)}/active-room-rents',
      );
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 12));
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));
      final decoded = text.isEmpty ? null : jsonDecode(text);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded is! Map<String, dynamic> ||
          decoded['success'] != true ||
          decoded['data'] is! List) {
        throw const RoomContractRentApiException(
          'Không thể xác minh giá hợp đồng của nhà trọ.',
        );
      }

      final result = <String, int>{};
      for (final item in decoded['data'] as List) {
        if (item is! Map<String, dynamic> ||
            item['roomId'] is! String ||
            item['contractId'] is! String ||
            item['monthlyRent'] is! int ||
            (item['monthlyRent'] as int) < 0) {
          throw const RoomContractRentApiException(
            'Backend trả về dữ liệu giá hợp đồng không hợp lệ.',
          );
        }
        result[item['roomId'] as String] = item['monthlyRent'] as int;
      }
      return result;
    } on RoomContractRentApiException {
      rethrow;
    } on SocketException {
      throw const RoomContractRentApiException(
        'Không kết nối được Backend hợp đồng.',
      );
    } on TimeoutException {
      throw const RoomContractRentApiException(
        'Backend hợp đồng phản hồi quá lâu.',
      );
    } on FormatException {
      throw const RoomContractRentApiException(
        'Backend trả về dữ liệu không đọc được.',
      );
    } finally {
      client.close(force: true);
    }
  }
}

class RoomContractRentApiException implements Exception {
  const RoomContractRentApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
