import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/account/data/repositories/mock_tenant_account_repository.dart';
import 'package:rentflow/features/tenant/contract/domain/entities/tenant_active_contract.dart';
import 'package:rentflow/features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/maintenance/data/repositories/mock_tenant_maintenance_repository.dart';

class _PendingContracts extends Fake implements TenantContractRepository {
  final pending = Completer<TenantActiveContract?>();

  @override
  Future<TenantActiveContract?> getActiveContract(String tenantId) =>
      pending.future;
}

void main() {
  test('reset discards account changes from the previous session', () async {
    final repository = MockTenantAccountRepository();
    final original = await repository.getProfile('demo-tenant');
    await repository.updateProfile(original.copyWith(fullName: 'Changed'));
    expect(repository.documents, isNotEmpty);
    repository.resetSession();
    expect(repository.documents, isEmpty);
    expect(
      (await repository.getProfile('demo-tenant')).fullName,
      original.fullName,
    );
  });

  test(
    'reset prevents an in-flight maintenance load from restoring data',
    () async {
      final contracts = _PendingContracts();
      final repository = MockTenantMaintenanceRepository(contracts);
      final loading = repository.getRequests('tenant');
      repository.resetSession();
      contracts.pending.complete(null);
      await expectLater(loading, throwsStateError);
      expect(repository.requests, isEmpty);
      expect(await repository.getRequests('tenant'), isEmpty);
    },
  );
}
