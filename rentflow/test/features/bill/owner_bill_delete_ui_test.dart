import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/bill/domain/entities/owner_invoice.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/bill/domain/usecases/owner_bill_usecases.dart';
import 'package:rentflow/features/bill/presentation/bloc/owner_bill_detail_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/owner_bill_detail_page.dart';
import 'package:rentflow/features/payment/domain/entities/payos_payment.dart';
import 'package:rentflow/features/payment/domain/repositories/payos_payment_repository.dart';
import 'package:rentflow/features/payment/presentation/bloc/payos_payment_cubit.dart';

void main() {
  testWidgets('Owner can delete an unpaid invoice from its detail page', (
    tester,
  ) async {
    final repository = _Repository(_invoice(paid: false));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Xóa hóa đơn'), findsOneWidget);
    await tester.ensureVisible(find.text('Xóa hóa đơn'));
    await tester.tap(find.text('Xóa hóa đơn'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa hóa đơn?'), findsOneWidget);
    expect(
      find.text('Bạn có chắc chắn muốn xóa hóa đơn này không?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Xóa hóa đơn').last);
    await tester.pumpAndSettle();
    expect(repository.deletedReason, '');
  });

  testWidgets(
    'paid invoice deletion requires a reason and shows cash warnings',
    (tester) async {
      final repository = _Repository(_invoice(paid: true));
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Xóa hóa đơn'));
      await tester.tap(find.text('Xóa hóa đơn'));
      await tester.pumpAndSettle();

      expect(find.text('Xóa hóa đơn đã phát sinh thanh toán?'), findsOneWidget);
      expect(find.textContaining('không tự động hoàn tiền'), findsOneWidget);
      expect(find.text('Lý do xóa *'), findsOneWidget);
      await tester.tap(find.text('Xóa hóa đơn').last);
      await tester.pump();
      expect(repository.deletedReason, isNull);
      await tester.enterText(find.byType(TextField), 'Lập nhầm hóa đơn');
      await tester.pump();
      await tester.tap(find.text('Xóa hóa đơn').last);
      await tester.pumpAndSettle();
      expect(repository.deletedReason, 'Lập nhầm hóa đơn');
    },
  );

  testWidgets('Manager detail does not expose invoice deletion', (
    tester,
  ) async {
    final repository = _Repository(_invoice(paid: false));
    await tester.pumpWidget(_app(repository, canDelete: false));
    await tester.pumpAndSettle();
    expect(find.text('Xóa hóa đơn'), findsNothing);
  });
}

Widget _app(_Repository repository, {bool canDelete = true}) =>
    RepositoryProvider<PayosPaymentRepository>.value(
      value: _NoPayosRepository(),
      child: BlocProvider(
        create: (context) =>
            PayosPaymentCubit(context.read<PayosPaymentRepository>()),
        child: MaterialApp(
          home: BlocProvider(
            create: (_) => OwnerBillDetailCubit(
              getBill: GetOwnerBill(repository),
              recordPayment: RecordOwnerBillPayment(repository),
              deleteBill: DeleteOwnerBill(repository),
              invoiceId: repository.invoice.id,
            )..load(),
            child: OwnerBillDetailPage(canDelete: canDelete),
          ),
        ),
      ),
    );

class _NoPayosRepository implements PayosPaymentRepository {
  @override
  Future<PayosOwnerChannel> getOwnerChannel() async => const PayosOwnerChannel(
    connected: false,
    enabled: false,
    connectionStatus: 'NOT_CONNECTED',
  );
  @override
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) => throw UnimplementedError();
  @override
  Future<PayosOwnerChannel> setEnabled(bool enabled) =>
      throw UnimplementedError();
  @override
  Future<void> disconnect() => throw UnimplementedError();
  @override
  Future<PayosCheckout> createCheckout(String invoiceId) =>
      throw UnimplementedError();
  @override
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId) =>
      throw UnimplementedError();
  @override
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId) =>
      throw UnimplementedError();
}

OwnerInvoice _invoice({required bool paid}) {
  final now = DateTime(2026, 12, 1);
  return OwnerInvoice(
    id: 'room_202612_contract',
    contractId: 'contract',
    tenantName: 'Tenant Demo',
    roomCode: 'P301',
    propertyId: 'property',
    propertyName: 'TQB',
    periodStart: now,
    periodEnd: DateTime(2026, 12, 31),
    createdAt: now,
    dueDate: DateTime(2027, 1, 5),
    paid: paid,
    totalAmountSnapshot: 1000000,
    paidAmountSnapshot: paid ? 1000000 : 0,
    lines: const [
      OwnerInvoiceLine(
        feeType: OwnerFeeType.rent,
        description: 'Tiền phòng',
        quantity: 1,
        unitPrice: 1000000,
        amount: 1000000,
      ),
    ],
  );
}

class _Repository implements OwnerBillRepository {
  _Repository(this.invoice);
  final OwnerInvoice invoice;
  String? deletedReason;

  @override
  Future<OwnerBillDirectory> getDirectory() async =>
      const OwnerBillDirectory(invoices: [], properties: []);

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async => invoice;

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) => Stream.value(invoice);

  @override
  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {
    deletedReason = reason;
  }

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {}
}
