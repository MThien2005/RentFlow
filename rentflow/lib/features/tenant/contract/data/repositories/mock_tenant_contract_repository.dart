import '../../domain/entities/tenant_active_contract.dart';
import '../../domain/repositories/tenant_contract_repository.dart';
import '../datasources/mock_tenant_contract_data_source.dart';
import '../models/tenant_contract_model.dart';

class MockTenantContractRepository implements TenantContractRepository {
  MockTenantContractRepository([MockTenantContractDataSource? dataSource])
    : _dataSource = dataSource ?? MockTenantContractDataSource();

  final MockTenantContractDataSource _dataSource;

  @override
  Future<TenantActiveContract?> getActiveContract(String tenantId) async {
    final contracts = await getActiveContracts(tenantId);
    return contracts.isEmpty ? null : contracts.first;
  }

  @override
  Future<List<TenantActiveContract>> getActiveContracts(String tenantId) async {
    return (await getContracts(tenantId)).contracts
        .where(
          (contract) => contract.contractStatus == TenantContractStatus.active,
        )
        .toList();
  }

  @override
  Future<TenantContractsOverview> getContracts(String tenantId) async {
    final docs = await _dataSource.contractsOfTenant(tenantId);
    final contracts = <TenantActiveContract>[];
    for (final doc in docs) {
      final room = MockTenantContractDataSource.rooms[doc['room_id']];
      if (room == null) {
        throw StateError('Không tìm thấy phòng của hợp đồng.');
      }
      contracts.add(
        TenantContractModel.fromMap(
          doc,
          contractId: doc['contract_id'] as String,
          tenantName:
              MockTenantContractDataSource.tenantNames[tenantId] ?? tenantId,
          createdByName:
              MockTenantContractDataSource.userNames[doc['created_by']] ??
              doc['created_by'] as String,
          roomCode: room['room_code']!,
          propertyName: room['property_name']!,
          address: room['address']!,
          photoAsset: room['photo']!,
          paymentStatus: TenantPaymentStatus.paid,
        ),
      );
    }
    return TenantContractsOverview(
      hasLinkedProfile: docs.isNotEmpty,
      contracts: contracts,
    );
  }
}
