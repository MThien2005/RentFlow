import '../entities/owner_invoice.dart';

abstract interface class OwnerBillRepository {
  Future<OwnerBillDirectory> getDirectory();

  Future<OwnerInvoice?> getInvoice(String invoiceId);

  /// Emits the authorized invoice snapshot and subsequent Firestore changes.
  Stream<OwnerInvoice?> watchInvoice(String invoiceId);

  Future<void> deleteInvoice(String invoiceId, {required String reason});

  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  });
}
