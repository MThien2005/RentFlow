import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../bill/domain/repositories/owner_bill_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Invoices of the assigned property only, behind the `bills` permission.
class ManagerBillRepository implements OwnerBillRepository {
  const ManagerBillRepository(this._inner, this._access);

  final OwnerBillRepository _inner;
  final ManagerAccess _access;

  @override
  Future<OwnerBillDirectory> getDirectory() async {
    _access.require(ManagerPermission.bills);
    final directory = await _inner.getDirectory();
    return OwnerBillDirectory(
      invoices: [
        for (final invoice in directory.invoices)
          if (_access.owns(invoice.propertyId)) invoice,
      ],
      properties: [
        for (final property in directory.properties)
          if (_access.owns(property.id)) property,
      ],
    );
  }

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async {
    _access.require(ManagerPermission.bills);
    final invoice = await _inner.getInvoice(invoiceId);
    return invoice != null && _access.owns(invoice.propertyId) ? invoice : null;
  }

  @override
  Future<void> markPaid(String invoiceId) async {
    if (await getInvoice(invoiceId) == null) {
      throw const OwnerBillException('Hóa đơn không thuộc nhà trọ của bạn.');
    }
    return _inner.markPaid(invoiceId);
  }
}
