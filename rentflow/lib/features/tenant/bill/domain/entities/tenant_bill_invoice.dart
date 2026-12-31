enum TenantBillStatus { paid, partiallyPaid, unpaid, overdue }

class TenantBillPayment {
  const TenantBillPayment({
    required this.amount,
    required this.method,
    required this.paidAt,
    required this.confirmedBy,
    this.note = '',
    this.paymentMethod,
    this.providerOrderCode,
  });

  final int amount;
  final String method;
  final DateTime paidAt;
  final String confirmedBy;
  final String note;
  final String? paymentMethod;
  final int? providerOrderCode;
}

enum TenantBillLineKind { rent, electricity, water, service, other }

class TenantBillLine {
  const TenantBillLine({
    required this.kind,
    required this.label,
    required this.amount,
    this.detail,
    this.chargeKind,
  });

  final TenantBillLineKind kind;
  final String label;
  final String? detail;
  final String? chargeKind;
  final int amount;
}

class TenantBillInvoice {
  const TenantBillInvoice({
    required this.id,
    required this.code,
    required this.tenantId,
    this.tenantProfileId,
    required this.period,
    required this.roomCode,
    required this.propertyName,
    required this.createdAt,
    required this.dueDate,
    required this.status,
    required this.lines,
    this.totalAmountSnapshot,
    this.paidAmountSnapshot = 0,
    this.remainingAmountSnapshot,
    this.payments = const [],
    this.paymentHistoryAvailable = true,
  });

  final String id;
  final String code;

  /// Authenticated Tenant account ID used by AppRouter guards.
  final String tenantId;

  /// Owner-scoped business Tenant document that owns the invoice.
  final String? tenantProfileId;
  final DateTime period;
  final String roomCode;
  final String propertyName;
  final DateTime createdAt;
  final DateTime dueDate;
  final TenantBillStatus status;
  final List<TenantBillLine> lines;
  final int? totalAmountSnapshot;
  final int? paidAmountSnapshot;
  final int? remainingAmountSnapshot;
  final List<TenantBillPayment> payments;

  /// False means the invoice is readable but current Rules do not grant access
  /// to its separate payment history collection.
  final bool paymentHistoryAvailable;

  int get total =>
      totalAmountSnapshot ?? lines.fold(0, (sum, line) => sum + line.amount);
  int get paidAmount => paidAmountSnapshot ?? 0;
  int get remaining => remainingAmountSnapshot ?? (total - paidAmount);
}
