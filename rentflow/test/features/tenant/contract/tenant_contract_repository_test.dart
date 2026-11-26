import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/contract/data/repositories/mock_tenant_contract_repository.dart';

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
}
