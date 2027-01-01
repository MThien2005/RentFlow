import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/bill/domain/entities/owner_invoice.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/bill/domain/usecases/owner_bill_usecases.dart';
import 'package:rentflow/features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/owner_bill_list_page.dart';

class _EmptyOwnerBillRepository implements OwnerBillRepository {
  @override
  Future<OwnerBillDirectory> getDirectory() async =>
      const OwnerBillDirectory(invoices: [], properties: []);

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async => null;

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) => Stream.value(null);

  @override
  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {}

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {}
}

void main() {
  testWidgets('an Owner with no invoices sees the empty state', (tester) async {
    final cubit = OwnerBillListCubit(
      GetOwnerBills(_EmptyOwnerBillRepository()),
    );
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: cubit,
          child: const OwnerBillListPage(
            bottomNavigationBar: SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chưa có hóa đơn.'), findsOneWidget);
    expect(find.text('Không tìm thấy hóa đơn phù hợp.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
