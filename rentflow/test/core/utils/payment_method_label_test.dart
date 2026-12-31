import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/core/utils/payment_method_label.dart';

void main() {
  test('payment method labels distinguish online and cash', () {
    expect(paymentMethodLabel('CASH'), 'Tiền mặt');
    expect(paymentMethodLabel('PAYOS'), 'Thanh toán online');
    expect(paymentMethodLabel('payos'), 'Thanh toán online');
    expect(paymentMethodLabel('UNKNOWN_INTERNAL_VALUE'), 'Khác');
    expect(paymentMethodLabel(null), 'Khác');
  });
}
