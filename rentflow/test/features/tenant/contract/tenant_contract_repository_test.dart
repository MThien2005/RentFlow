import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/contract/data/repositories/mock_tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/contract/domain/entities/tenant_active_contract.dart';
import 'package:rentflow/features/tenant/contract/domain/usecases/get_tenant_contracts.dart';
import 'package:rentflow/features/tenant/contract/presentation/bloc/tenant_contract_cubit.dart';

class _OverviewRepository extends MockTenantContractRepository {
  TenantContractsOverview overview = const TenantContractsOverview(
    hasLinkedProfile: false,
    contracts: [],
  );
  bool fail = false;

  @override
  Future<TenantContractsOverview> getContracts(String userDocumentId) async {
    if (fail) throw StateError('permission-denied');
    return overview;
  }
}

void main() {
  final repository = MockTenantContractRepository();

  test('returns only the active contract of the requesting tenant', () async {
    final contract = await repository.getActiveContract('demo-tenant');

    expect(contract, isNotNull);
    expect(contract!.code, 'HD0018');
    expect(contract.representativeTenantName, 'Nguyễn Văn A');
    expect(contract.roomCode, 'A302');
    expect(contract.moveOutDate, isNull);
  });

  test('another tenant sees no contract', () async {
    expect(await repository.getActiveContract('other-tenant'), isNull);
  });

  test(
    'contract states distinguish unlinked, empty, loaded and failed',
    () async {
      final source = _OverviewRepository();
      final cubit = TenantContractCubit(GetTenantContracts(source));
      addTearDown(cubit.close);
      await cubit.load('account');
      expect(cubit.state, isA<TenantContractUnlinked>());
      source.overview = const TenantContractsOverview(
        hasLinkedProfile: true,
        contracts: [],
      );
      await cubit.load('account');
      expect(cubit.state, isA<TenantContractEmpty>());
      source.overview = TenantContractsOverview(
        hasLinkedProfile: true,
        contracts: (await repository.getContracts('demo-tenant')).contracts,
      );
      await cubit.load('account');
      expect((cubit.state as TenantContractLoaded).contracts, hasLength(2));
      source.fail = true;
      await cubit.load('account');
      expect(cubit.state, isA<TenantContractFailure>());
    },
  );
}
