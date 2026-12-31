abstract interface class TenantLinkRepository {
  Future<bool> isTenantLinked(String tenantId);
  Future<String> createInvitation(String tenantId, {String? contractId});
  Future<bool> submitInvitation(String code);
  Future<List<Map<String, dynamic>>> invitationsForTenant(String tenantId);
  Future<List<Map<String, dynamic>>> requestsForInvitation(String invitationId);
  Future<void> approveRequest(
    String invitationId,
    String tenantUid, {
    String? contractId,
  });
  Future<void> cancelInvitation(String invitationId);
}
