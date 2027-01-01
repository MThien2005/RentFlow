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

  Stream<OwnerInvoice?> watch(String invoiceId) =>
      _repository.watchInvoice(invoiceId);
}

class DeleteOwnerBill {
  const DeleteOwnerBill(this._repository);

  final OwnerBillRepository _repository;

  Future<void> call(String invoiceId, {required String reason}) =>
      _repository.deleteInvoice(invoiceId, reason: reason);
}

class RecordOwnerBillPayment {
  const RecordOwnerBillPayment(this._repository);

  final OwnerBillRepository _repository;

  Future<void> call({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) => _repository.recordPayment(
    invoiceId: invoiceId,
    paymentId: paymentId,
    amount: amount,
    paidAt: paidAt,
    note: note,
  );
}
