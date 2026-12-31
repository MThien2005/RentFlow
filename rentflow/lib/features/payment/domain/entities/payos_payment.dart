class PayosOwnerChannel {
  const PayosOwnerChannel({
    required this.connected,
    required this.enabled,
    required this.connectionStatus,
    this.accountName,
    this.accountNumber,
    this.bankName,
  });

  final bool connected;
  final bool enabled;
  final String connectionStatus;
  final String? accountName;
  final String? accountNumber;
  final String? bankName;
}

class PayosCheckout {
  const PayosCheckout({
    required this.orderCode,
    required this.status,
    required this.amount,
    this.checkoutUrl,
    this.qrCode,
  });

  final int orderCode;
  final String status;
  final int amount;
  final String? checkoutUrl;
  final String? qrCode;
}

class PayosPaymentStatus {
  const PayosPaymentStatus({
    required this.status,
    this.orderCode,
    this.paidAmount,
    this.remainingAmount,
  });

  final String status;
  final int? orderCode;
  final int? paidAmount;
  final int? remainingAmount;
}
