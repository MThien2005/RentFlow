import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/pages/login_page.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/presentation/pages/tenant_bill_detail_page.dart';
import 'package:rentflow/features/tenant/bill/presentation/widgets/tenant_bill_widgets.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_dashboard_page.dart';
import 'package:rentflow/main.dart';

const _propertyId = 'rfstg_test_payos_53959cc743';
const _roomId = 'rfstg_payos01_53959cc743';
const _contractId = 'rfstg_payos_contract_53959cc743';
const _tenantProfileId = 'rfstg_tenant_cutover_post';
const _invoiceId = '$_roomId' '_202612_' '$_contractId';
const _api = 'https://rentflow-backend-staging.vercel.app';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Staging real payOS 10,000 VND acceptance', (tester) async {
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.environment, 'staging');
    expect(FirebaseEnvironment.app.options.projectId, 'rentflow-staging-2026');
    expect(
      Uri.parse(FirebaseEnvironment.apiBaseUrl).host,
      'rentflow-backend-staging.vercel.app',
    );

    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final user = auth.currentUser;
    expect(
      user,
      isNotNull,
      reason: 'Use the existing Staging Simulator session.',
    );
    await user!.reload();
    final active = auth.currentUser!;
    final token = await active.getIdToken(true);
    if (token == null || token.isEmpty) {
      fail('The active Staging session did not return a Firebase ID token.');
    }

    const role = String.fromEnvironment('STAGING_PAYOS_ROLE');
    if (role == 'owner') {
      expect(active.email, 'owner.rfstg@rentflow.invalid');
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final profile = await firestore.doc('Tenants/$_tenantProfileId').get();
      expect(profile.exists, isTrue);
      expect(profile.data()?['owner_id'], active.uid);
      expect(profile.data()?['link_status'], 'LINKED');

      final channel = await _request(
        'GET',
        '/api/payments/owner-channel',
        token,
      );
      expect(channel.statusCode, 200);
      final channelData = (channel.body['data'] as Map).cast<String, dynamic>();
      expect(channelData['connected'], isTrue);
      expect(channelData['enabled'], isTrue);

      final periodStart = DateTime.utc(2026, 12, 1);
      final periodEnd = DateTime.utc(2026, 12, 31);
      final rent = <String, dynamic>{
        'invoice_detail_id': '${_invoiceId}_0',
        'fee_type': 'RENT',
        'description': 'Tiền thuê phòng PAYOS-01',
        'quantity': 1,
        'unit_price': 10000,
        'amount': 10000,
        'monthly_rent_snapshot': 10000,
        'rent_calculation_method': 'FULL_MONTH',
        'rent_days': 31,
        'rent_period_days': 31,
        'rent_start_date': periodStart.toIso8601String(),
        'rent_end_date': periodEnd.toIso8601String(),
      };
      final response = await _request(
        'POST',
        '/api/billing/invoices',
        token,
        body: {
          'invoiceId': _invoiceId,
          'propertyId': _propertyId,
          'invoice': {
            'invoice_id': _invoiceId,
            'invoice_type': 'REGULAR',
            'room_id': _roomId,
            'contract_id': _contractId,
            'tenant_id': _tenantProfileId,
            'property_id': _propertyId,
            'property_name': 'TEST PAYOS',
            'room_code': 'PAYOS-01',
            'tenant_name': profile.data()?['full_name'] ?? 'Staging Tenant',
            'monthly_rent_snapshot': 10000,
            'rent_calculation_method': 'FULL_MONTH',
            'rent_days': 31,
            'rent_period_days': 31,
            'rent_start_date': periodStart.toIso8601String(),
            'rent_end_date': periodEnd.toIso8601String(),
            'electricity_billing_mode': 'FIXED_PER_ROOM',
            'water_billing_mode': 'FIXED_PER_ROOM',
            'billing_period': '12/2026',
            'period_start': periodStart.toIso8601String(),
            'period_end': periodEnd.toIso8601String(),
            'total_amount': 10000,
            'due_date': DateTime.utc(2027, 1, 5).toIso8601String(),
          },
          'details': [rent],
        },
      );
      expect(
        response.statusCode,
        200,
        reason:
            'Backend issue invoice response: ${response.body['error'] ?? 'unavailable'}',
      );

      final invoice = await firestore.doc('Invoices/$_invoiceId').get();
      final detail = await firestore
          .doc('InvoiceDetails/${_invoiceId}_0')
          .get();
      final summary = await firestore
          .doc('ContractBillingSummaries/$_contractId')
          .get();
      expect(invoice.exists, isTrue);
      expect(invoice.data()?['total_amount'], 10000);
      expect(invoice.data()?['paid_amount'], 0);
      expect(invoice.data()?['remaining_amount'], 10000);
      expect(invoice.data()?['invoice_status'], 'UNPAID');
      expect(invoice.data()?['tenant_user_id'], isNotNull);
      expect(detail.data()?['amount'], 10000);
      expect(summary.data()?['unpaid_invoice_count'], 1);
      expect(
        (await firestore.doc('Notifications/${_invoiceId}_TENANT').get())
            .exists,
        isTrue,
      );
      return;
    }

    expect(role, 'tenant');
    expect(active.email, 'tenant.replacement.rfstg@rentflow.invalid');
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    final mapping = await firestore
        .doc('AuthUidMappings/${active.uid}')
        .get(const GetOptions(source: Source.server));
    final tenantUserId = mapping.data()?['user_document_id'];
    expect(tenantUserId, isA<String>());
    final linkedProfile = await firestore
        .doc('Tenants/$_tenantProfileId')
        .get(const GetOptions(source: Source.server));
    expect(linkedProfile.data()?['user_id'], tenantUserId);
    expect(linkedProfile.data()?['owner_id'], isNotEmpty);
    final tenantInvoices = await FirestoreTenantBillRepository(
      firestore,
      auth,
    ).getInvoices(tenantUserId as String);
    expect(
      tenantInvoices.any((invoice) => invoice.id == _invoiceId),
      isTrue,
      reason:
          'The linked Tenant Client SDK query must return the issued invoice.',
    );
    await tester.pumpWidget(const MyApp());
    await _liveWait(tester, const Duration(seconds: 4));
    var dashboard = find.byType(TenantDashboardPage);
    if (dashboard.evaluate().isEmpty) {
      final login = find.byType(LoginPage);
      expect(login, findsOneWidget);
      final loginContext = tester.element(login);
      final authCubit = loginContext.read<AuthCubit>();
      expect(
        authCubit.currentUser?.role,
        UserRole.tenant,
        reason: 'The current Tenant session must restore its verified profile.',
      );
      Navigator.of(
        loginContext,
      ).pushNamedAndRemoveUntil(AppRoutes.tenantHome, (_) => false);
      await _liveWait(tester, const Duration(seconds: 3));
      dashboard = find.byType(TenantDashboardPage);
    }
    expect(dashboard, findsOneWidget);
    Navigator.of(tester.element(dashboard)).pushNamed(AppRoutes.tenantBills);
    await _liveWait(tester, const Duration(seconds: 25));
    final targetTile = find.byWidgetPredicate(
      (widget) => widget is TenantBillTile && widget.invoice.id == _invoiceId,
    );
    expect(
      targetTile,
      findsOneWidget,
      reason: find.text('Không thể tải danh sách hóa đơn.').evaluate().isNotEmpty
          ? 'The authenticated Tenant invoice stream failed.'
          : 'The Tenant invoice list did not publish the issued 10,000 VND invoice.',
    );
    final selectedInvoice = (targetTile.evaluate().single.widget as TenantBillTile)
        .invoice;
    expect(
      tester.element(targetTile).read<AuthCubit>().currentUser?.id,
      selectedInvoice.tenantId,
      reason: 'AppRouter must receive the authenticated Tenant account ID.',
    );
    await tester.ensureVisible(targetTile);
    await tester.tap(targetTile);
    await _liveWait(tester, const Duration(seconds: 2));
    expect(find.byType(TenantBillDetailPage), findsOneWidget);
    expect(find.text('TEST PAYOS'), findsOneWidget);
    expect(find.text('PAYOS-01'), findsOneWidget);
    expect(find.text('10.000 đ'), findsWidgets);
    expect(find.text('Thanh toán online'), findsOneWidget);
    await tester.tap(find.text('Thanh toán online'));
    await _liveWait(tester, const Duration(seconds: 20));
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('10.000').evaluate(), isNotEmpty);
    expect(find.textContaining('Mã đơn').evaluate(), isNotEmpty);
    expect(tester.takeException(), isNull);

    // Leave the real checkout QR visible for the user to scan. This test run
    // intentionally remains attached; do not perform a transfer or webhook.
    await Future<void>.delayed(const Duration(days: 1));
  });
}

Future<void> _liveWait(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.runAsync(() => Future<void>.delayed(duration));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<({int statusCode, Map<String, dynamic> body})> _request(
  String method,
  String path,
  String token, {
  Map<String, dynamic>? body,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.openUrl(method, Uri.parse('$_api$path'));
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close().timeout(const Duration(seconds: 35));
    final decoded =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    return (statusCode: response.statusCode, body: decoded);
  } finally {
    client.close(force: true);
  }
}
