import '../entities/tenant_active_contract.dart';

abstract interface class TenantContractRepository {
  /// Returns the active contract that belongs to [tenantId], or null if none.
  Future<TenantActiveContract?> getActiveContract(String tenantId);
  Future<List<TenantActiveContract>> getActiveContracts(String userDocumentId);
  Future<TenantContractsOverview> getContracts(String userDocumentId);
}
