class ContractTerminationBlocker {
  const ContractTerminationBlocker({required this.code, required this.message});

  final String code;
  final String message;
}

class ContractTerminationPreview {
  const ContractTerminationPreview({
    required this.contractId,
    required this.canTerminate,
    required this.blockers,
    required this.invoices,
  });

  final String contractId;
  final bool canTerminate;
  final List<ContractTerminationBlocker> blockers;
  final List<ContractTerminationInvoicePreview> invoices;
}

class ContractTerminationInvoicePreview {
  const ContractTerminationInvoicePreview({
    required this.id,
    required this.period,
    required this.type,
    required this.status,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
  });

  final String id;
  final String period;
  final String type;
  final String status;
  final int totalAmount;
  final int paidAmount;
  final int remainingAmount;
}
