/// User-facing labels for the payment method values stored by the Backend.
/// Unknown provider values stay generic instead of exposing internal codes.
String paymentMethodLabel(String? method) {
  switch (method?.trim().toUpperCase()) {
    case 'CASH':
      return 'Tiền mặt';
    case 'PAYOS':
      return 'Thanh toán online';
    default:
      return 'Khác';
  }
}
