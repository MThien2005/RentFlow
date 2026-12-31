import '../../domain/entities/payos_payment.dart';
import '../../domain/repositories/payos_payment_repository.dart';
import '../datasources/payos_api_data_source.dart';

class HybridPayosPaymentRepository implements PayosPaymentRepository {
  const HybridPayosPaymentRepository(this._api);
  final PayosApiDataSource _api;

  @override
  Future<PayosOwnerChannel> getOwnerChannel() async =>
      _channel(await _api.getOwnerChannel());

  @override
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) async => _channel(
    await _api.connect(
      clientId: clientId.trim(),
      apiKey: apiKey.trim(),
      checksumKey: checksumKey.trim(),
    ),
  );

  @override
  Future<PayosOwnerChannel> setEnabled(bool enabled) async =>
      _channel(await _api.setEnabled(enabled));

  @override
  Future<void> disconnect() => _api.disconnect();

  @override
  Future<PayosCheckout> createCheckout(String invoiceId) async {
    final data = await _api.createCheckout(invoiceId);
    final orderCode = data['orderCode'];
    final amount = data['amount'];
    if (orderCode is! int || amount is! int || data['status'] is! String) {
      throw const PayosApiException(
        'Backend trả về payment order không hợp lệ.',
        code: 'API_RESPONSE_INVALID',
      );
    }
    return PayosCheckout(
      orderCode: orderCode,
      status: data['status'] as String,
      amount: amount,
      checkoutUrl: data['checkoutUrl'] as String?,
      qrCode: data['qrCode'] as String?,
    );
  }

  @override
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId) async {
    final data = await _api.paymentStatus(invoiceId);
    final status = data['status'];
    if (status is! String) {
      throw const PayosApiException(
        'Trạng thái thanh toán không hợp lệ.',
        code: 'API_RESPONSE_INVALID',
      );
    }
    return PayosPaymentStatus(
      status: status,
      orderCode: data['orderCode'] as int?,
      paidAmount: data['paidAmount'] as int?,
      remainingAmount: data['remainingAmount'] as int?,
    );
  }

  @override
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId) async {
    final data = await _api.cancelCheckout(invoiceId);
    final status = data['status'];
    if (status is! String) {
      throw const PayosApiException(
        'Trạng thái hủy thanh toán không hợp lệ.',
        code: 'API_RESPONSE_INVALID',
      );
    }
    return PayosPaymentStatus(
      status: status,
      orderCode: data['orderCode'] as int?,
      paidAmount: data['paidAmount'] as int?,
      remainingAmount: data['remainingAmount'] as int?,
    );
  }

  static PayosOwnerChannel _channel(Map<String, dynamic> data) {
    if (data['connected'] is! bool ||
        data['enabled'] is! bool ||
        data['connectionStatus'] is! String) {
      throw const PayosApiException(
        'Backend trả về trạng thái payOS không hợp lệ.',
        code: 'API_RESPONSE_INVALID',
      );
    }
    return PayosOwnerChannel(
      connected: data['connected'] as bool,
      enabled: data['enabled'] as bool,
      connectionStatus: data['connectionStatus'] as String,
      accountName: data['accountName'] as String?,
      accountNumber: data['accountNumber'] as String?,
      bankName: data['bankName'] as String?,
    );
  }
}
