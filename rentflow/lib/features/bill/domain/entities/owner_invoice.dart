enum OwnerInvoiceState { paid, unpaid, overdue }

/// Mirrors the `fee_type` values of `InvoiceDetails`.
enum OwnerFeeType { rent, electricity, water, service, other }

class OwnerInvoiceLine {
  const OwnerInvoiceLine({
    required this.feeType,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.amount,
    this.serviceId,
    this.utilityReadingId,
  });

  final OwnerFeeType feeType;
  final String description;
  final int quantity;
  final int unitPrice;
  final int amount;
  final String? serviceId;
  final String? utilityReadingId;
}

class OwnerInvoice {
  const OwnerInvoice({
    required this.id,
    required this.contractId,
    required this.tenantName,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    required this.periodStart,
    required this.periodEnd,
    required this.createdAt,
    required this.dueDate,
    required this.paid,
    required this.lines,
    this.paidAt,
  });

  final String id;
  final String contractId;
  final String tenantName;
  final String roomCode;
  final String propertyId;
  final String propertyName;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime createdAt;
  final DateTime dueDate;
  final bool paid;
  final DateTime? paidAt;
  final List<OwnerInvoiceLine> lines;

  String get code => id.toUpperCase();

  int get total => lines.fold(0, (sum, line) => sum + line.amount);

  /// Only paid invoices count as collected revenue.
  int get paidAmount => paid ? total : 0;

  int get remaining => total - paidAmount;

  OwnerInvoiceState stateAt(DateTime now) => paid
      ? OwnerInvoiceState.paid
      : dueDate.isBefore(DateTime(now.year, now.month, now.day))
      ? OwnerInvoiceState.overdue
      : OwnerInvoiceState.unpaid;

  int amountOf(OwnerFeeType type) => lines
      .where((line) => line.feeType == type)
      .fold(0, (sum, line) => sum + line.amount);
}

class OwnerBillDirectory {
  const OwnerBillDirectory({required this.invoices, required this.properties});

  final List<OwnerInvoice> invoices;
  final List<({String id, String name})> properties;
}

class OwnerBillException implements Exception {
  const OwnerBillException(this.message);

  final String message;

  @override
  String toString() => message;
}
