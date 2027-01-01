import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/usecases/contract_termination_api_usecases.dart';
import 'package:rentflow/features/contract/domain/usecases/owner_contract_usecases.dart';
import 'package:rentflow/features/contract/presentation/bloc/contract_edit_cubit.dart';
import 'package:rentflow/features/contract/presentation/bloc/owner_contract_detail_cubit.dart';
import 'package:rentflow/features/contract/presentation/pages/owner_contract_detail_page.dart';
import 'package:rentflow/features/tenant/link/domain/tenant_link_repository.dart';

class _GetContract implements GetOwnerContract {
  _GetContract(this.contract);

  final OwnerContract contract;

  @override
  Future<OwnerContract?> call(String contractId) async => contract;
}

class _UpdateTerms implements UpdateOwnerContractTerms {
  final drafts = <ContractTermsDraft>[];

  @override
  Future<void> call(ContractTermsDraft draft) async => drafts.add(draft);
}

class _TenantLinks implements TenantLinkRepository {
  @override
  Future<void> approveRequest(
    String invitationId,
    String tenantUid, {
    String? contractId,
  }) async {}

  @override
  Future<void> cancelInvitation(String invitationId) async {}

  @override
  Future<String> createInvitation(
    String tenantId, {
    String? contractId,
  }) async => 'invitation-01';

  @override
  Future<bool> isTenantLinked(String tenantId) async => true;

  @override
  Future<List<Map<String, dynamic>>> invitationsForTenant(
    String tenantId,
  ) async => const [];

  @override
  Future<List<Map<String, dynamic>>> requestsForInvitation(
    String invitationId,
  ) async => const [];

  @override
  Future<bool> submitInvitation(String code) async => true;
}

void main() {
  testWidgets('editing contract closes safely and refreshes details', (
    tester,
  ) async {
    final contract = OwnerContract(
      contractId: 'contract-edit-01',
      contractEnded: false,
      createdAt: DateTime(2026, 12, 1),
      createdByName: 'Owner',
      depositAmount: 1000000,
      endDate: DateTime(2027, 12, 30),
      monthlyRent: 6500000,
      moveInDate: DateTime(2026, 12, 1),
      startDate: DateTime(2026, 12, 1),
      representativeTenantId: 'tenant-01',
      tenantName: 'Tenant',
      roomId: 'room-01',
      roomCode: 'P301',
      propertyId: 'property-01',
      propertyName: 'TQB',
      address: 'Address',
      photoAsset: '',
      signedAt: DateTime(2026, 12, 1),
      note: 'Ghi chú cũ',
    );
    final getContract = _GetContract(contract);
    final updateTerms = _UpdateTerms();
    final detailCubit = OwnerContractDetailCubit(
      getContract,
      contract.contractId,
    );
    final editCubit = ContractEditCubit(updateTerms);
    addTearDown(detailCubit.close);
    addTearDown(editCubit.close);
    await detailCubit.load();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: detailCubit),
          BlocProvider.value(value: editCubit),
        ],
        child: RepositoryProvider<TenantLinkRepository>.value(
          value: _TenantLinks(),
          child: const MaterialApp(
            home: OwnerContractDetailPage(canTerminate: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final editButton = find.byKey(const Key('ownerEditContractButton'));
    await tester.ensureVisible(editButton);
    await tester.pumpAndSettle();
    await tester.tap(editButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Chỉnh sửa hợp đồng'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '7000000');
    await tester.enterText(find.byType(TextField).last, 'Ghi chú mới');
    await tester.tap(find.byKey(const Key('ownerSaveContractTermsButton')));
    await tester.pumpAndSettle();

    expect(updateTerms.drafts, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(updateTerms.drafts.single.monthlyRent, 7000000);
    expect(updateTerms.drafts.single.note, 'Ghi chú mới');
    expect(getContract.contract.contractId, contract.contractId);
    expect(tester.takeException(), isNull);
  });
}
