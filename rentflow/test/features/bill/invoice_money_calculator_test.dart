import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/bill/domain/services/invoice_money_calculator.dart';

void main() {
  const calculator = InvoiceMoneyCalculator();

  test('calculates rent and per-unit charges exactly in integer VND', () {
    expect(calculator.lineAmount(quantity: 1, unitPrice: 1250000), 1250000);
    expect(calculator.lineAmount(quantity: 23, unitPrice: 4200), 96600);
    expect(calculator.total([1250000, 96600, 17500]), 1364100);
  });

  test('uses confirmed meter delta and rate to calculate utility fee', () {
    expect(calculator.utilityQuantity(previous: 321, current: 358), 37);
    expect(calculator.lineAmount(quantity: 37, unitPrice: 3500), 129500);
  });

  test('rejects negative values, decreasing readings, and VND overflow', () {
    expect(
      () => calculator.lineAmount(quantity: -1, unitPrice: 100),
      throwsFormatException,
    );
    expect(
      () => calculator.lineAmount(quantity: 2, unitPrice: -1),
      throwsFormatException,
    );
    expect(
      () => calculator.utilityQuantity(previous: 15, current: 14),
      throwsFormatException,
    );
    expect(
      () => calculator.lineAmount(quantity: 9223372036854775807, unitPrice: 2),
      throwsFormatException,
    );
    expect(() => calculator.total([1, -1]), throwsFormatException);
  });
}
