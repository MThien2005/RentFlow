import '../entities/owner_invoice.dart';

abstract interface class OwnerBillRepository {
  Future<OwnerBillDirectory> getDirectory();

  Future<OwnerInvoice?> getInvoice(String invoiceId);

  Future<void> markPaid(String invoiceId);
}
