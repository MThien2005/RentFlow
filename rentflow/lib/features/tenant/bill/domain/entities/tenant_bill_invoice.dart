enum TenantBillStatus { paid, unpaid }

enum TenantBillLineKind { rent, electricity, water, service }

class TenantBillLine {
  const TenantBillLine({
    required this.kind,
    required this.label,
    required this.amount,
    this.detail,
  });

  final TenantBillLineKind kind;
  final String label;
  final String? detail;
  final int amount;
}

class TenantBillInvoice {
  const TenantBillInvoice({
    required this.id,
    required this.code,
    required this.tenantId,
    required this.period,
    required this.roomCode,
    required this.propertyName,
    required this.createdAt,
    required this.dueDate,
    required this.status,
    required this.lines,
  });

  final String id;
  final String code;
  final String tenantId;
  final DateTime period;
  final String roomCode;
  final String propertyName;
  final DateTime createdAt;
  final DateTime dueDate;
  final TenantBillStatus status;
  final List<TenantBillLine> lines;

  int get total => lines.fold(0, (sum, line) => sum + line.amount);
}
