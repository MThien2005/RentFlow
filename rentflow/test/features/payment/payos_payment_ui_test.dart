import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rentflow/features/payment/domain/entities/payos_payment.dart';
import 'package:rentflow/features/payment/domain/repositories/payos_payment_repository.dart';
import 'package:rentflow/features/payment/presentation/bloc/payos_payment_cubit.dart';
import 'package:rentflow/features/payment/presentation/pages/owner_payment_setup_page.dart';
import 'package:rentflow/features/payment/presentation/widgets/tenant_payos_checkout.dart';
import 'package:rentflow/features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import 'package:rentflow/features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/domain/usecases/get_tenant_invoices.dart';
import 'package:rentflow/features/tenant/bill/presentation/bloc/tenant_bill_cubit.dart';

class _TenantBillRepository implements TenantBillRepository {
  _TenantBillRepository(this.changes);
  final Stream<List<TenantBillInvoice>> changes;

  @override
  Future<List<TenantBillInvoice>> getInvoices(String tenantId) async =>
      const [];

  @override
  Stream<List<TenantBillInvoice>> watchInvoices(String tenantId) => changes;
}

TenantBillInvoice _invoice({
  TenantBillStatus status = TenantBillStatus.unpaid,
  List<TenantBillPayment> payments = const [],
  int paid = 0,
}) => TenantBillInvoice(
  id: 'invoice-1',
  code: 'INVOICE-1',
  tenantId: 'tenant-user-1',
  tenantProfileId: 'tenant-profile-1',
  period: DateTime(2027, 1),
  roomCode: 'A-01',
  propertyName: 'Nhà trọ',
  createdAt: DateTime(2027, 1, 1),
  dueDate: DateTime(2027, 1, 5),
  status: status,
  lines: const [
    TenantBillLine(
      kind: TenantBillLineKind.rent,
      label: 'Tiền thuê',
      amount: 125000,
    ),
  ],
  totalAmountSnapshot: 125000,
  paidAmountSnapshot: paid,
  remainingAmountSnapshot: 125000 - paid,
  payments: payments,
);

class _PayosRepository implements PayosPaymentRepository {
  bool connected = false;
  bool enabled = false;
  int checkoutRequests = 0;
  int statusRequests = 0;

  @override
  Future<PayosOwnerChannel> getOwnerChannel() async => _channel();
  @override
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) async {
    expect(clientId, 'test-client-id-123');
    expect(apiKey, 'test-api-key-123');
    expect(checksumKey, 'test-checksum-key-123');
    connected = true;
    return _channel();
  }

  @override
  Future<PayosOwnerChannel> setEnabled(bool value) async {
    enabled = value;
    return _channel();
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    enabled = false;
  }

  @override
  Future<PayosCheckout> createCheckout(String invoiceId) async {
    expect(invoiceId, 'invoice-1');
    checkoutRequests += 1;
    return const PayosCheckout(
      orderCode: 123456789,
      status: 'PENDING',
      amount: 125000,
      checkoutUrl: 'https://pay.payos.vn/web/test',
      qrCode: 'rentflow-test-qr',
    );
  }

  @override
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId) async {
    expect(invoiceId, 'invoice-1');
    statusRequests += 1;
    return const PayosPaymentStatus(
      status: 'PENDING',
      orderCode: 123456789,
      paidAmount: 0,
      remainingAmount: 125000,
    );
  }

  @override
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId) async =>
      const PayosPaymentStatus(status: 'CANCELLED');

  PayosOwnerChannel _channel() => PayosOwnerChannel(
    connected: connected,
    enabled: enabled,
    connectionStatus: connected ? 'CONNECTED' : 'NOT_CONNECTED',
    accountName: connected ? 'Owner' : null,
    accountNumber: connected ? '12345678' : null,
    bankName: connected ? 'Test Bank' : null,
  );
}

void main() {
  testWidgets(
    'Owner payment setup loads channel and connects using entered credentials',
    (tester) async {
      final repository = _PayosRepository();
      await tester.pumpWidget(
        RepositoryProvider<PayosPaymentRepository>.value(
          value: repository,
          child: BlocProvider(
            create: (_) => PayosPaymentCubit(repository),
            child: const MaterialApp(home: OwnerPaymentSetupPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa kết nối'), findsNWidgets(2));
      await tester.enterText(
        find.byType(TextField).at(0),
        'test-client-id-123',
      );
      await tester.enterText(find.byType(TextField).at(1), 'test-api-key-123');
      await tester.enterText(
        find.byType(TextField).at(2),
        'test-checksum-key-123',
      );
      await tester.ensureVisible(find.text('Kết nối payOS').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kết nối payOS').last);
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận cập nhật webhook payOS'), findsOneWidget);
      expect(
        find.textContaining('webhook hiện tại có thể bị thay thế'),
        findsOneWidget,
      );
      await tester.tap(find.text('Đã xác nhận, tiếp tục'));
      await tester.pumpAndSettle();
      expect(repository.connected, isTrue);
      await tester.drag(find.byType(ListView), const Offset(0, 1000));
      await tester.pumpAndSettle();
      expect(find.text('Đã kết nối payOS'), findsOneWidget);
      expect(find.text('Test Bank'), findsOneWidget);
      await tester.ensureVisible(find.byType(TextField).at(1));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets('Owner can cancel before payOS webhook configuration changes', (
    tester,
  ) async {
    final repository = _PayosRepository();
    await tester.pumpWidget(
      RepositoryProvider<PayosPaymentRepository>.value(
        value: repository,
        child: BlocProvider(
          create: (_) => PayosPaymentCubit(repository),
          child: const MaterialApp(home: OwnerPaymentSetupPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'test-client-id-123');
    await tester.enterText(find.byType(TextField).at(1), 'test-api-key-123');
    await tester.enterText(
      find.byType(TextField).at(2),
      'test-checksum-key-123',
    );
    await tester.ensureVisible(find.text('Kết nối payOS').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết nối payOS').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(repository.connected, isFalse);
    expect(find.text('Chưa kết nối'), findsWidgets);
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.controller?.text, isEmpty);
    }
  });

  testWidgets(
    'Tenant checkout button requests Backend checkout and renders QR/status actions',
    (tester) async {
      final repository = _PayosRepository();
      var refreshed = false;
      await tester.pumpWidget(
        RepositoryProvider<PayosPaymentRepository>.value(
          value: repository,
          child: BlocProvider(
            create: (_) => PayosPaymentCubit(repository),
            child: MaterialApp(
              home: Scaffold(
                body: TenantPayosCheckoutButton(
                  invoice: _invoice(),
                  onStatusRefreshed: () => refreshed = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Thanh toán online'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(repository.checkoutRequests, 1);
      expect(find.textContaining('Mã đơn 123456789'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      await tester.tap(find.text('Kiểm tra trạng thái'));
      await tester.pumpAndSettle();
      expect(repository.statusRequests, 1);
      expect(refreshed, isTrue);
      expect(
        find.textContaining('Trạng thái thanh toán: Đang chờ thanh toán'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'confirmed matching payOS transaction closes QR once and shows success',
    (tester) async {
      final repository = _PayosRepository();
      final changes = StreamController<List<TenantBillInvoice>>.broadcast();
      final billCubit = TenantBillCubit(
        GetTenantInvoices(_TenantBillRepository(changes.stream)),
      );
      await billCubit.watch('tenant-user-1');
      changes.add([_invoice()]);
      await tester.pump();
      await tester.pump();

      await tester.pumpWidget(
        RepositoryProvider<PayosPaymentRepository>.value(
          value: repository,
          child: BlocProvider<TenantBillCubit>.value(
            value: billCubit,
            child: BlocProvider(
              create: (_) => PayosPaymentCubit(repository),
              child: MaterialApp(
                home: Scaffold(
                  body: BlocBuilder<TenantBillCubit, TenantBillState>(
                    builder: (context, state) {
                      final current = state is TenantBillLoaded
                          ? state.invoices.single
                          : _invoice();
                      return TenantPayosCheckoutButton(invoice: current);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Thanh toán online'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(QrImageView), findsOneWidget);

      final paidAt = DateTime(2027, 1, 2, 9, 15);
      final paidInvoice = _invoice(
        status: TenantBillStatus.paid,
        paid: 125000,
        payments: [
          TenantBillPayment(
            amount: 125000,
            method: 'Thanh toán online · payOS',
            paymentMethod: 'PAYOS',
            providerOrderCode: 123456789,
            paidAt: paidAt,
            confirmedBy: 'payOS',
          ),
        ],
      );
      changes.add([paidInvoice]);
      await tester.pump();
      expect(
        (billCubit.state as TenantBillLoaded).invoices.single.status,
        TenantBillStatus.paid,
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Thanh toán thành công'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('125.000 đ'), findsOneWidget);
      expect(find.text('123456789'), findsOneWidget);
      expect(find.textContaining('09:15'), findsOneWidget);
      expect(find.text('Thanh toán online · payOS'), findsOneWidget);

      changes.add([paidInvoice]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Thanh toán thành công'), findsOneWidget);
      await tester.tap(find.text('Hoàn tất'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('Thanh toán thành công'), findsNothing);
      expect(find.text('Thanh toán online'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await changes.close();
    },
  );
}
