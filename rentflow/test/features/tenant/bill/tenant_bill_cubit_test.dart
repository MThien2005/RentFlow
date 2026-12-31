import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import 'package:rentflow/features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/domain/usecases/get_tenant_invoices.dart';
import 'package:rentflow/features/tenant/bill/presentation/bloc/tenant_bill_cubit.dart';

class _ControlledRepository implements TenantBillRepository {
  _ControlledRepository(this.changes);

  final Stream<List<TenantBillInvoice>> changes;

  @override
  Future<List<TenantBillInvoice>> getInvoices(String tenantId) async =>
      const [];

  @override
  Stream<List<TenantBillInvoice>> watchInvoices(String tenantId) => changes;
}

final _invoice = TenantBillInvoice(
  id: 'bill-1',
  code: 'BILL-1',
  tenantId: 'users-document-id',
  tenantProfileId: 'business-tenant-id',
  period: DateTime(2026, 12),
  roomCode: 'A-01',
  propertyName: 'Home A',
  createdAt: DateTime(2026, 12, 1),
  dueDate: DateTime(2027, 1, 5),
  status: TenantBillStatus.unpaid,
  lines: const [
    TenantBillLine(kind: TenantBillLineKind.rent, label: 'Rent', amount: 10),
  ],
  totalAmountSnapshot: 10,
);
final _paidInvoice = TenantBillInvoice(
  id: 'bill-2',
  code: 'BILL-2',
  tenantId: 'users-document-id',
  tenantProfileId: 'business-tenant-id',
  period: DateTime(2027, 1),
  roomCode: 'A-01',
  propertyName: 'Home A',
  createdAt: DateTime(2027, 1, 1),
  dueDate: DateTime(2027, 1, 5),
  status: TenantBillStatus.paid,
  lines: const [
    TenantBillLine(kind: TenantBillLineKind.rent, label: 'Rent', amount: 10),
  ],
  totalAmountSnapshot: 10,
);

void main() {
  test('watch emits invoice snapshots and close cancels the stream', () async {
    final cancelled = Completer<void>();
    final controller = StreamController<List<TenantBillInvoice>>(
      onCancel: cancelled.complete,
    );
    final cubit = TenantBillCubit(
      GetTenantInvoices(_ControlledRepository(controller.stream)),
    );
    final states = <TenantBillState>[];
    final errors = <Object>[];
    final stateSubscription = cubit.stream.listen(
      states.add,
      onError: errors.add,
    );

    await cubit.watch('users-document-id');
    controller.add([_invoice]);
    await Future<void>.delayed(Duration.zero);

    expect(states.last, isA<TenantBillLoaded>());
    expect((states.last as TenantBillLoaded).invoices.single.id, 'bill-1');
    expect(errors, isEmpty);

    await cubit.close();
    await cancelled.future;
    controller.add(const []);
    await Future<void>.delayed(Duration.zero);
    expect(errors, isEmpty);
    await stateSubscription.cancel();
    await controller.close();
  });

  test(
    'watch surfaces stream failure without replacing it with mock data',
    () async {
      final controller = StreamController<List<TenantBillInvoice>>();
      final cubit = TenantBillCubit(
        GetTenantInvoices(_ControlledRepository(controller.stream)),
      );
      final states = <TenantBillState>[];
      final subscription = cubit.stream.listen(states.add);
      await cubit.watch('users-document-id');
      controller.addError(StateError('permission-denied'));
      await Future<void>.delayed(Duration.zero);

      expect(states.last, isA<TenantBillFailure>());
      await cubit.close();
      await subscription.cancel();
      await controller.close();
    },
  );

  test('live invoice updates preserve the selected status filter', () async {
    final controller = StreamController<List<TenantBillInvoice>>();
    final cubit = TenantBillCubit(
      GetTenantInvoices(_ControlledRepository(controller.stream)),
    );
    await cubit.watch('users-document-id');
    controller.add([_invoice, _paidInvoice]);
    await Future<void>.delayed(Duration.zero);
    cubit.select(TenantBillStatus.paid);

    controller.add([_invoice, _paidInvoice]);
    await Future<void>.delayed(Duration.zero);

    final state = cubit.state as TenantBillLoaded;
    expect(state.filter, TenantBillStatus.paid);
    expect(state.visible.map((invoice) => invoice.id), ['bill-2']);
    await cubit.close();
    await controller.close();
  });
}
