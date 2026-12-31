import '../entities/tenant_bill_invoice.dart';
import '../repositories/tenant_bill_repository.dart';

class GetTenantInvoices {
  const GetTenantInvoices(this._repository);
  final TenantBillRepository _repository;

  Future<List<TenantBillInvoice>> call(String tenantId) =>
      _repository.getInvoices(tenantId);

  Stream<List<TenantBillInvoice>> watch(String tenantId) =>
      _repository.watchInvoices(tenantId);
}
