import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/presentation/bloc/owner_contract_create_cubit.dart';
import 'package:rentflow/features/contract/presentation/widgets/owner_contract_create_dialog.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

class _Repository implements OwnerContractRepository {
  ContractTenant? match;
  final pending = Completer<String>();
  int creates = 0;
  ContractDraft? saved;

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async => match;

  @override
  Future<String> createContract(ContractDraft draft) {
    creates++;
    saved = draft;
    return pending.future;
  }

  @override
  Future<OwnerContract?> getContract(String contractId) =>
      throw UnimplementedError();

  @override
  Future<OwnerContractDirectory> getDirectory() => throw UnimplementedError();

  @override
  Future<void> terminateContract(ContractTerminationDraft draft) =>
      throw UnimplementedError();
}

ContractDraft draft() => ContractDraft(
  propertyId: 'house',
  roomId: 'room',
  tenantName: 'Nguyen Van A',
  tenantPhone: '0901234567',
  endDate: DateTime.now().add(const Duration(days: 365)),
  monthlyRent: 1000000,
  depositAmount: 500000,
  note: '',
);

void main() {
  test(
    'duplicate save is ignored and existing tenant requires confirmation',
    () async {
      final repository = _Repository()
        ..match = const ContractTenant(
          id: 'existing',
          name: 'A',
          phone: '0901234567',
        );
      final cubit = OwnerContractCreateCubit(repository);
      addTearDown(cubit.close);
      final confirm = Completer<bool>();
      final first = cubit.save(draft(), (_) => confirm.future);
      await Future<void>.delayed(Duration.zero);
      await cubit.save(draft(), (_) async => true);
      expect(repository.creates, 0);
      confirm.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(repository.creates, 1);
      expect(repository.saved!.reuseTenantId, 'existing');
      repository.pending.complete('contract');
      await first;
      expect(cubit.state, isA<OwnerContractCreateSuccess>());
    },
  );

  test('declining reuse cancels the write and failures are surfaced', () async {
    final repository = _Repository()
      ..match = const ContractTenant(
        id: 'existing',
        name: 'A',
        phone: '0901234567',
      );
    final cubit = OwnerContractCreateCubit(repository);
    addTearDown(cubit.close);
    await cubit.save(draft(), (_) async => false);
    expect(repository.creates, 0);
    expect(cubit.state, isA<OwnerContractCreateReady>());
    repository.match = null;
    final save = cubit.save(draft(), (_) async => true);
    await Future<void>.delayed(Duration.zero);
    repository.pending.completeError(StateError('write denied'));
    await save;
    expect(
      (cubit.state as OwnerContractCreateFailure).message,
      contains('write denied'),
    );
  });

  testWidgets('form validates and closes with the saved contract', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository();
    const room = RoomRecord(
      id: 'room',
      code: 'A01',
      propertyId: 'house',
      floor: null,
      areaSqm: 20,
      rentVnd: 1000000,
      type: null,
      status: RoomStatus.vacant,
      photoAsset: '',
    );
    final inventory = RoomInventory(
      properties: [
        PropertyRecord(
          id: 'house',
          name: 'Nhà',
          address: 'Địa chỉ',
          ownerId: 'owner',
          floorCount: null,
          createdAt: null,
          status: PropertyStatus.active,
          photoAssets: const [],
        ),
      ],
      rooms: const [room],
      tenants: const [],
      contracts: const [],
      invoices: const [],
      utilityReadings: const [],
      repairRequests: const [],
    );
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => BlocProvider(
                    create: (_) => OwnerContractCreateCubit(repository),
                    child: OwnerContractCreateDialog(
                      inventory: inventory,
                      initialRoom: room,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo hợp đồng'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập họ và tên.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Họ và tên'),
      'Nguyen Van A',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Số điện thoại'),
      '0901234567',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tiền cọc (đ)'),
      '500000',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo hợp đồng'));
    await tester.pump();
    expect(repository.creates, 1);
    repository.pending.complete('contract');
    await tester.pumpAndSettle();
    expect(result, 'contract');
    expect(tester.takeException(), isNull);
  });
}
