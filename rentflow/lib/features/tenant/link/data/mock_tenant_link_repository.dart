import '../domain/tenant_link_repository.dart';

class MockTenantLinkRepository implements TenantLinkRepository {
  @override
  Future<bool> isTenantLinked(String tenantId) async => false;
  @override
  Future<String> createInvitation(
    String tenantId, {
    String? contractId,
  }) async => 'mock-link-code';
  @override
  Future<bool> submitInvitation(String code) async => false;
  @override
  Future<List<Map<String, dynamic>>> invitationsForTenant(
    String tenantId,
  ) async => const [];
  @override
  Future<List<Map<String, dynamic>>> requestsForInvitation(
    String invitationId,
  ) async => const [];
  @override
  Future<void> approveRequest(
    String invitationId,
    String tenantUid, {
    String? contractId,
  }) async {}
  @override
  Future<void> cancelInvitation(String invitationId) async {}
}
