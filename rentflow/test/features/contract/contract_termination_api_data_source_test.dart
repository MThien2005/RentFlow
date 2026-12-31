import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/contract/data/datasources/contract_termination_api_data_source.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';

class _RefreshingUser extends Fake implements User {
  final refreshRequests = <bool>[];

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    refreshRequests.add(forceRefresh);
    return forceRefresh ? 'fresh-token' : 'cached-token';
  }
}

class _RefreshingAuth extends Fake implements FirebaseAuth {
  _RefreshingAuth(this.user);
  final User user;

  @override
  User? get currentUser => user;
}

void main() {
  test(
    'GET preview force-refreshes and retries once after token rejection',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final user = _RefreshingUser();
      var requestCount = 0;
      final seenTokens = <String?>[];
      final requestSeen = Completer<void>();
      server.listen((request) async {
        requestCount++;
        seenTokens.add(request.headers.value(HttpHeaders.authorizationHeader));
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        if (requestCount == 1) {
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(
            jsonEncode({
              'success': false,
              'error': {
                'code': 'AUTH_TOKEN_INVALID',
                'message':
                    'The Firebase ID token is invalid, expired, or revoked.',
              },
            }),
          );
        } else {
          request.response.statusCode = HttpStatus.ok;
          request.response.write(
            jsonEncode({
              'success': true,
              'data': {
                'contract': {'id': 'contract-01'},
                'canTerminate': true,
                'blockers': [],
                'invoices': [],
              },
            }),
          );
        }
        await request.response.close();
        if (requestCount == 2) requestSeen.complete();
      });

      final source = ContractTerminationApiDataSource(
        auth: _RefreshingAuth(user),
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      final preview = await source.getPreview('contract-01');
      await requestSeen.future;

      expect(preview.canTerminate, isTrue);
      expect(requestCount, 2);
      expect(user.refreshRequests, [false, true]);
      expect(seenTokens, ['Bearer cached-token', 'Bearer fresh-token']);
    },
  );

  test(
    'second rejected GET reports a Vietnamese expired-session message',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requestCount = 0;
      server.listen((request) async {
        requestCount++;
        await request.drain<void>();
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'success': false,
            'error': {'code': 'AUTH_TOKEN_INVALID', 'message': 'server text'},
          }),
        );
        await request.response.close();
      });

      final source = ContractTerminationApiDataSource(
        auth: _RefreshingAuth(_RefreshingUser()),
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      await expectLater(
        source.getPreview('contract-01'),
        throwsA(
          isA<ContractTerminationApiException>()
              .having((error) => error.code, 'code', 'AUTH_SESSION_INVALID')
              .having(
                (error) => error.message,
                'message',
                contains('Vui lòng đăng nhập lại'),
              ),
        ),
      );
      expect(requestCount, 2);
    },
  );

  test(
    'contract deletion preview is authenticated and maps safety blockers',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final user = _RefreshingUser();
      final seen = <String>[];
      server.listen((request) async {
        seen.add(
          '${request.method} ${request.uri.path} ${request.headers.value(HttpHeaders.authorizationHeader)}',
        );
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'success': true,
            'data': {
              'canDelete': false,
              'action': 'ARCHIVED',
              'hasHistory': true,
              'blockers': ['Tiền cọc chưa được quyết toán.'],
              'contract': {
                'id': 'ended-01',
                'status': 'ENDED',
                'roomId': 'room-01',
                'tenantId': 'tenant-01',
                'endDate': '2026-12-20T00:00:00.000Z',
                'terminationReason': 'Thỏa thuận',
              },
            },
          }),
        );
        await request.response.close();
      });
      final source = ContractTerminationApiDataSource(
        auth: _RefreshingAuth(user),
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      final preview = await source.getDeletionPreview('ended-01');
      expect(preview.canDelete, isFalse);
      expect(preview.action, 'ARCHIVED');
      expect(preview.hasHistory, isTrue);
      expect(preview.blockers, ['Tiền cọc chưa được quyết toán.']);
      expect(preview.roomId, 'room-01');
      expect(
        seen.single,
        contains(
          'GET /api/contracts/ended-01/deletion-preview Bearer cached-token',
        ),
      );
    },
  );

  test(
    'delete request accepts only permanent delete or archive action',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final seen = <String>[];
      server.listen((request) async {
        seen.add('${request.method} ${request.uri.path}');
        final body = await utf8.decoder.bind(request).join();
        expect(jsonDecode(body), {'reason': 'Hồ sơ đã kết thúc.'});
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'success': true,
            'data': {'action': 'ARCHIVED'},
          }),
        );
        await request.response.close();
      });
      final source = ContractTerminationApiDataSource(
        auth: _RefreshingAuth(_RefreshingUser()),
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      expect(
        await source.deleteOrArchive('ended-01', 'Hồ sơ đã kết thúc.'),
        'ARCHIVED',
      );
      expect(seen, ['POST /api/contracts/ended-01/delete']);
    },
  );

  test('updates contract terms through authenticated Backend API', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <String>[];
    server.listen((request) async {
      seen.add(
        '${request.method} ${request.uri.path} ${request.headers.value(HttpHeaders.authorizationHeader)}',
      );
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      expect(body, {
        'endDate': '2027-12-30',
        'monthlyRent': 4500000,
        'note': 'Đã thống nhất điều chỉnh.',
        'expected': {
          'endDate': '2027-12-30',
          'monthlyRent': 4000000,
          'note': 'Ghi chú cũ',
        },
      });
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'success': true,
          'data': {'contractId': 'contract-01', 'idempotent': false},
        }),
      );
      await request.response.close();
    });
    final source = ContractTerminationApiDataSource(
      auth: _RefreshingAuth(_RefreshingUser()),
      baseUrl: 'http://127.0.0.1:${server.port}',
    );
    await source.updateTerms(
      ContractTermsDraft(
        contractId: 'contract-01',
        endDate: DateTime(2027, 12, 30),
        monthlyRent: 4500000,
        note: 'Đã thống nhất điều chỉnh.',
        expectedEndDate: DateTime(2027, 12, 30),
        expectedMonthlyRent: 4000000,
        expectedNote: 'Ghi chú cũ',
      ),
    );
    expect(seen, [
      'PATCH /api/contracts/contract-01/terms Bearer cached-token',
    ]);
  });
}
