import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/bill/data/datasources/billing_api_data_source.dart';

class _TokenUser extends Fake implements User {
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      'test-id-token';
}

class _TokenAuth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => _TokenUser();
}

void main() {
  test(
    'invoice issue sends Firebase ID token and JSON-safe invoice snapshot',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requestSeen = Completer<void>();
      server.listen((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/api/billing/invoices');
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          'Bearer test-id-token',
        );
        final body =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        expect(body['invoiceId'], 'room-01_202701');
        expect(body['propertyId'], 'property-01');
        expect(body['invoice'].containsKey('tenant_user_id'), isFalse);
        expect(body['invoice']['period_start'], '2027-01-01T00:00:00.000Z');
        expect((body['details'] as List).single['amount'], 125000);
        expect(
          (body['details'] as List).single.containsKey('tenant_user_id'),
          isFalse,
        );
        request.response.statusCode = HttpStatus.created;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'success': true,
            'data': {'invoiceId': body['invoiceId']},
          }),
        );
        await request.response.close();
        requestSeen.complete();
      });

      final source = BillingApiDataSource(
        auth: _TokenAuth(),
        baseUrl: 'http://127.0.0.1:${server.port}',
      );
      await source.issueInvoice(
        invoiceId: 'room-01_202701',
        invoice: {
          'invoice_id': 'room-01_202701',
          'property_id': 'property-01',
          'tenant_user_id': 'client-must-not-control-recipient',
          'period_start': Timestamp.fromDate(DateTime.utc(2027, 1, 1)),
          'created_at': Timestamp.fromDate(DateTime.utc(2027, 1, 1)),
        },
        details: [
          {
            'invoice_detail_id': 'room-01_202701_0',
            'amount': 125000,
            'tenant_user_id': 'client-must-not-control-recipient',
          },
        ],
      );
      await requestSeen.future;
    },
  );

  test('API rejection is surfaced without a Firestore fallback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.forbidden;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'success': false,
          'error': {
            'code': 'BILLING_SCOPE_DENIED',
            'message': 'Ngoài phạm vi được giao.',
          },
        }),
      );
      await request.response.close();
    });
    final source = BillingApiDataSource(
      auth: _TokenAuth(),
      baseUrl: 'http://127.0.0.1:${server.port}',
    );

    await expectLater(
      source.deleteInvoice('invoice-01', reason: 'Hủy do lập nhầm'),
      throwsA(
        isA<BillingApiException>()
            .having((error) => error.code, 'code', 'BILLING_SCOPE_DENIED')
            .having(
              (error) => error.message,
              'message',
              'Ngoài phạm vi được giao.',
            ),
      ),
    );
  });
}
