import '../entities/tenant_bill_invoice.dart';

abstract interface class TenantBillRepository {
  /// Invoices that belong to [tenantId], newest period first.
  Future<List<TenantBillInvoice>> getInvoices(String tenantId);

  /// Emits the current invoice list and subsequent changes while subscribed.
  Stream<List<TenantBillInvoice>> watchInvoices(String tenantId);
}
