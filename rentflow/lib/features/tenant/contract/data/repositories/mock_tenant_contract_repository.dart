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
    final docs = await _dataSource.contractsOfTenant(tenantId);
    for (final doc in docs) {
      if (doc['contract_status'] != 'ACTIVE') continue;
      final room = MockTenantContractDataSource.rooms[doc['room_id']];
      if (room == null) {
        throw StateError('Không tìm thấy phòng của hợp đồng.');
      }
      return TenantContractModel.fromMap(
        doc,
        tenantName:
            MockTenantContractDataSource.tenantNames[tenantId] ?? tenantId,
        createdByName:
            MockTenantContractDataSource.userNames[doc['created_by']] ??
            doc['created_by'] as String,
        roomCode: room['room_code']!,
        propertyName: room['property_name']!,
        address: room['address']!,
        photoAsset: room['photo']!,
      );
    }
    return null;
  }
}
