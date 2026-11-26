import '../entities/owner_invoice.dart';
import '../repositories/owner_bill_repository.dart';

class GetOwnerBills {
  const GetOwnerBills(this._repository);

  final OwnerBillRepository _repository;

  Future<OwnerBillDirectory> call() => _repository.getDirectory();
}

class GetOwnerBill {
  const GetOwnerBill(this._repository);

  final OwnerBillRepository _repository;

  Future<OwnerInvoice?> call(String invoiceId) =>
      _repository.getInvoice(invoiceId);
}

class MarkOwnerBillPaid {
  const MarkOwnerBillPaid(this._repository);

  final OwnerBillRepository _repository;

  Future<void> call(String invoiceId) => _repository.markPaid(invoiceId);
}
