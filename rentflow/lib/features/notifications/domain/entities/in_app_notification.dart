enum InAppNotificationType {
  managerAssignmentUpdated,
  invoiceIssued,
  invoicePaymentReceived,
  maintenanceRequestCreated,
  maintenanceStatusUpdated,
  contractCreated,
  contractEnded,
}

class InAppNotification {
  const InAppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
    this.invoiceId,
    this.paymentTransactionId,
    this.maintenanceRequestId,
    this.contractId,
    this.managerScoped = false,
  });

  final String id;
  final InAppNotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;
  final String? invoiceId;
  final String? paymentTransactionId;
  final String? maintenanceRequestId;
  final String? contractId;

  /// Manager property events have per-manager read state in a separate path.
  final bool managerScoped;
}
