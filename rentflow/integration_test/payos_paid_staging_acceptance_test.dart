import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/pages/login_page.dart';
import 'package:rentflow/features/bill/presentation/pages/owner_bill_detail_page.dart';
import 'package:rentflow/features/bill/presentation/bloc/owner_bill_detail_cubit.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import 'package:rentflow/features/dashboard_owner/presentation/bloc/owner_dashboard_cubit.dart';
import 'package:rentflow/features/dashboard_owner/presentation/bloc/owner_dashboard_state.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_notifications_page.dart';
import 'package:rentflow/features/payment/presentation/widgets/tenant_payos_checkout.dart';
import 'package:rentflow/features/tenant/bill/presentation/pages/tenant_bill_detail_page.dart';
import 'package:rentflow/features/tenant/bill/presentation/bloc/tenant_bill_cubit.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_dashboard_page.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_notifications_page.dart';
import 'package:rentflow/main.dart';

const _invoiceId =
    'rfstg_payos01_53959cc743_202612_rfstg_payos_contract_53959cc743';
const _api = 'https://rentflow-backend-staging.vercel.app';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'verified Staging payOS payment is visible in the real AppRouter',
    (tester) async {
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.environment, 'staging');
      expect(
        FirebaseEnvironment.app.options.projectId,
        'rentflow-staging-2026',
      );
      expect(
        Uri.parse(FirebaseEnvironment.apiBaseUrl).host,
        'rentflow-backend-staging.vercel.app',
      );

      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final user = auth.currentUser;
      expect(
        user,
        isNotNull,
        reason: 'Use the already signed-in Staging session.',
      );
      final active = user!;
      final token = await active.getIdToken(true);
      expect(token, isNotEmpty);
      final role = await _getRole(token!);
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final invoice = await firestore
          .doc('Invoices/$_invoiceId')
          .get(const GetOptions(source: Source.server));
      expect(invoice.exists, isTrue);
      final data = invoice.data()!;
      expect(data['invoice_status'], 'PAID');
      expect(data['total_amount'], 10000);
      expect(data['paid_amount'], 10000);
      expect(data['remaining_amount'], 0);

      Query<Map<String, dynamic>> paymentsQuery = firestore
          .collection('PaymentTransactions')
          .where('invoice_id', isEqualTo: _invoiceId);
      if (role == 'OWNER') {
        paymentsQuery = paymentsQuery.where('owner_id', isEqualTo: active.uid);
      } else {
        final mapping = await firestore
            .doc('AuthUidMappings/${active.uid}')
            .get(const GetOptions(source: Source.server));
        final tenantUserId = mapping.data()?['user_document_id'];
        expect(tenantUserId, isA<String>());
        paymentsQuery = paymentsQuery
            .where('tenant_id', isEqualTo: data['tenant_id'])
            .where('owner_id', isEqualTo: data['owner_id'])
            .where('tenant_user_id', isEqualTo: tenantUserId);
      }
      final payments = await paymentsQuery.get(
        const GetOptions(source: Source.server),
      );
      final successful = payments.docs.where((doc) {
        final item = doc.data();
        return item['transaction_status'] == 'SUCCESS' &&
            item['payment_method'] == 'PAYOS' &&
            item['amount'] == 10000;
      }).toList();
      expect(successful, hasLength(1));

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 20),
      );
      if (role == 'OWNER') {
        expect(active.email, 'owner.rfstg@rentflow.invalid');
        var dashboard = find.byType(OwnerDashboardPage);
        if (dashboard.evaluate().isEmpty) {
          final login = find.byType(LoginPage);
          expect(login, findsOneWidget);
          final loginContext = tester.element(login);
          expect(
            loginContext.read<AuthCubit>().currentUser?.role,
            UserRole.owner,
          );
          Navigator.of(
            loginContext,
          ).pushNamedAndRemoveUntil(AppRoutes.ownerDashboard, (_) => false);
          await _wait(tester, const Duration(seconds: 3));
          dashboard = find.byType(OwnerDashboardPage);
        }
        expect(dashboard, findsOneWidget);
        final navigator = Navigator.of(tester.element(dashboard));
        navigator.pushNamed(AppRoutes.billDetails, arguments: _invoiceId);
        await _wait(tester, const Duration(seconds: 8));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(OwnerBillDetailPage), findsOneWidget);
        final detailState = tester
            .element(find.byType(OwnerBillDetailPage))
            .read<OwnerBillDetailCubit>()
            .state;
        expect(
          detailState,
          isA<OwnerBillDetailLoaded>(),
          reason: detailState is OwnerBillDetailFailure
              ? detailState.message
              : 'Owner invoice detail state: ${detailState.runtimeType}',
        );
        final loadedOwner = detailState as OwnerBillDetailLoaded;
        expect(loadedOwner.invoice.total, 10000);
        expect(loadedOwner.invoice.paidAmount, 10000);
        expect(loadedOwner.invoice.remaining, 0);
        expect(find.text('Đã thanh toán'), findsWidgets);
        _expectAmountsVisible(tester);
        expect(find.textContaining('Thanh toán online'), findsOneWidget);
        expect(find.text('Xác nhận thanh toán'), findsNothing);

        navigator.pop();
        await _wait(tester, const Duration(seconds: 2));
        final dashboardState = tester
            .element(find.byType(OwnerDashboardPage))
            .read<OwnerDashboardCubit>()
            .state;
        expect(
          dashboardState,
          isA<OwnerDashboardLoaded>(),
          reason: 'Owner revenue dashboard should load real Staging data.',
        );
        expect(
          (dashboardState as OwnerDashboardLoaded)
              .snapshot
              .monthlyRevenueVnd,
          greaterThanOrEqualTo(10000),
          reason: 'The 10,000 VND paid invoice must contribute to revenue.',
        );
        await tester.tap(find.byTooltip('Thông báo').first);
        await _wait(tester, const Duration(seconds: 2));
        expect(find.byType(OwnerNotificationsPage), findsOneWidget);
        expect(find.text('Đã nhận thanh toán online'), findsWidgets);
      } else {
        expect(role, 'TENANT');
        expect(active.email, 'tenant.replacement.rfstg@rentflow.invalid');
        var dashboard = find.byType(TenantDashboardPage);
        if (dashboard.evaluate().isEmpty) {
          final login = find.byType(LoginPage);
          expect(login, findsOneWidget);
          final loginContext = tester.element(login);
          expect(
            loginContext.read<AuthCubit>().currentUser?.role,
            UserRole.tenant,
          );
          Navigator.of(
            loginContext,
          ).pushNamedAndRemoveUntil(AppRoutes.tenantHome, (_) => false);
          await _wait(tester, const Duration(seconds: 3));
          dashboard = find.byType(TenantDashboardPage);
        }
        expect(dashboard, findsOneWidget);
        final navigator = Navigator.of(tester.element(dashboard));
        navigator.pushNamed(AppRoutes.tenantBillDetail, arguments: _invoiceId);
        await _waitForTenantInvoiceLoad(tester);
        expect(find.byType(TenantBillInvoiceTargetPage), findsOneWidget);
        final tenantState = tester
            .element(find.byType(TenantBillInvoiceTargetPage))
            .read<TenantBillCubit>()
            .state;
        expect(
          tenantState,
          isA<TenantBillLoaded>(),
          reason: 'Tenant invoice list state: ${tenantState.runtimeType}',
        );
        final tenantInvoices = (tenantState as TenantBillLoaded).invoices;
        expect(
          tenantInvoices.where((item) => item.id == _invoiceId),
          hasLength(1),
          reason: 'The signed-in Tenant must see the issued invoice.',
        );
        expect(find.text('Đã thanh toán'), findsWidgets);
        _expectAmountsVisible(tester);
        expect(find.textContaining('Thanh toán online'), findsOneWidget);
        expect(find.byType(TenantPayosCheckoutButton), findsNothing);

        navigator.pop();
        await _wait(tester, const Duration(seconds: 1));
        await tester.tap(find.byTooltip('Thông báo').first);
        await _wait(tester, const Duration(seconds: 2));
        expect(find.byType(TenantNotificationsPage), findsOneWidget);
        expect(find.text('Đã nhận thanh toán online'), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    },
  );
}

void _expectAmountsVisible(WidgetTester tester) {
  final amounts = <String>[
    ...tester.widgetList<Text>(find.byType(Text)).map(
      (widget) => widget.textSpan?.toPlainText() ?? widget.data ?? '',
    ),
    ...tester.widgetList<RichText>(find.byType(RichText)).map(
      (widget) => widget.text.toPlainText(),
    ),
  ]
      .toList(growable: false);
  expect(
    amounts.any((value) => value.contains('10.000')),
    isTrue,
    reason: 'The paid amount must be visible in the detail UI: $amounts',
  );
  expect(
    amounts.any((value) => RegExp(r'^0(?:\s*[đ₫])?$').hasMatch(value.trim())),
    isTrue,
    reason:
        'The zero remaining balance must be visible in the detail UI: $amounts',
  );
}

Future<String> _getRole(String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(Uri.parse('$_api/api/auth/me'));
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200);
    return (body['data'] as Map<String, dynamic>)['role'] as String;
  } finally {
    client.close(force: true);
  }
}

Future<void> _wait(WidgetTester tester, Duration duration) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(duration));
  await tester.pump();
}

Future<void> _waitForTenantInvoiceLoad(WidgetTester tester) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    final target = find.byType(TenantBillInvoiceTargetPage);
    if (target.evaluate().isNotEmpty) {
      final state = tester.element(target).read<TenantBillCubit>().state;
      if (state is! TenantBillLoading) return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
  }
}
