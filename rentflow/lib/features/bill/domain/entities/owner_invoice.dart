enum OwnerInvoiceState { paid, partiallyPaid, unpaid, overdue }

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
    this.previousReading,
    this.currentReading,
    this.unit,
    this.detail,
    this.chargeKind,
  });

  final OwnerFeeType feeType;
  final String description;
  final int quantity;
  final int unitPrice;
  final int amount;
  final String? serviceId;
  final String? utilityReadingId;
  final int? previousReading;
  final int? currentReading;
  final String? unit;
  final String? detail;
  final String? chargeKind;
}

class OwnerInvoicePayment {
  const OwnerInvoicePayment({
    required this.amount,
    required this.method,
    required this.paidAt,
    required this.confirmedBy,
    this.note = '',
  });

  final int amount;
  final String method;
  final DateTime paidAt;
  final String confirmedBy;
  final String note;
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
    this.totalAmountSnapshot,
    this.paidAmountSnapshot,
    this.payments = const [],
    this.finalSettlement = false,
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
  final int? totalAmountSnapshot;
  final int? paidAmountSnapshot;
  final List<OwnerInvoicePayment> payments;
  final bool finalSettlement;

  String get code => id.toUpperCase();

  int get total =>
      totalAmountSnapshot ?? lines.fold(0, (sum, line) => sum + line.amount);

  /// Only paid invoices count as collected revenue.
  int get paidAmount => paidAmountSnapshot ?? (paid ? total : 0);

  int get remaining => (total - paidAmount).clamp(0, total);

  OwnerInvoiceState stateAt(DateTime now) {
    if (remaining == 0) return OwnerInvoiceState.paid;
    if (dueDate.isBefore(DateTime(now.year, now.month, now.day))) {
      return OwnerInvoiceState.overdue;
    }
    if (paidAmount > 0) return OwnerInvoiceState.partiallyPaid;
    return OwnerInvoiceState.unpaid;
  }

  int amountOf(OwnerFeeType type) => lines
      .where((line) => line.feeType == type)
      .fold(0, (sum, line) => sum + line.amount);
}

class OwnerBillDirectory {
  const OwnerBillDirectory({
    required this.invoices,
    required this.properties,
    this.retainedReceipts = const [],
  });

  final List<OwnerInvoice> invoices;
  final List<({String id, String name})> properties;
  final List<OwnerInvoiceRetainedReceipt> retainedReceipts;
}

/// Cash received before an invoice was cancelled. It remains revenue history,
/// while the cancelled invoice itself is excluded from active billing totals.
class OwnerInvoiceRetainedReceipt {
  const OwnerInvoiceRetainedReceipt({
    required this.invoiceId,
    required this.propertyId,
    required this.periodStart,
    required this.amount,
  });

  final String invoiceId;
  final String propertyId;
  final DateTime periodStart;
  final int amount;
}

class OwnerBillException implements Exception {
  const OwnerBillException(this.message);

  final String message;

  @override
  String toString() => message;
}
