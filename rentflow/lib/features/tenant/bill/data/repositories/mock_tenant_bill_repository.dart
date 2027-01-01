import '../../domain/entities/tenant_bill_invoice.dart';
import '../../domain/repositories/tenant_bill_repository.dart';
import '../datasources/mock_tenant_bill_data_source.dart';

class MockTenantBillRepository implements TenantBillRepository {
  @override
  Future<List<TenantBillInvoice>> getInvoices(String tenantId) async => [
    for (final invoice in MockTenantBillDataSource.invoices)
      if (invoice.tenantId == tenantId) invoice,
  ];

  @override
  Stream<List<TenantBillInvoice>> watchInvoices(String tenantId) =>
      Stream.fromFuture(getInvoices(tenantId));
}
