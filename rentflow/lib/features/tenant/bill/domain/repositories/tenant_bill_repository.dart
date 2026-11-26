import '../entities/tenant_bill_invoice.dart';

abstract interface class TenantBillRepository {
  /// Invoices that belong to [tenantId], newest period first.
  Future<List<TenantBillInvoice>> getInvoices(String tenantId);
}
