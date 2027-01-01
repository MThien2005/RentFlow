class ContractDeletionPreview {
  const ContractDeletionPreview({
    required this.canDelete,
    required this.action,
    required this.status,
    required this.roomId,
    required this.tenantId,
    required this.endDate,
    required this.reason,
    required this.hasHistory,
    required this.blockers,
  });

  final bool canDelete;
  final String action;
  final String status;
  final String roomId;
  final String tenantId;
  final DateTime? endDate;
  final String reason;
  final bool hasHistory;
  final List<String> blockers;
}
