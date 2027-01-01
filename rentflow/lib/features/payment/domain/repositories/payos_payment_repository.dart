import '../entities/payos_payment.dart';

abstract interface class PayosPaymentRepository {
  Future<PayosOwnerChannel> getOwnerChannel();
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  });
  Future<PayosOwnerChannel> setEnabled(bool enabled);
  Future<void> disconnect();
  Future<PayosCheckout> createCheckout(String invoiceId);
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId);
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId);
}
