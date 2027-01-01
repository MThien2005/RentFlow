import '../entities/invoice_creation.dart';

/// Uses integer VND arithmetic and rejects values Firestore cannot store.
class InvoiceMoneyCalculator {
  const InvoiceMoneyCalculator();

  static final BigInt _maxFirestoreInteger = BigInt.parse(
    '9223372036854775807',
  );

  int lineAmount({required int quantity, required int unitPrice}) {
    if (quantity < 0 || unitPrice < 0) {
      throw const FormatException('Số lượng và đơn giá không được âm.');
    }
    final amount = BigInt.from(quantity) * BigInt.from(unitPrice);
    if (amount > _maxFirestoreInteger) {
      throw const FormatException('Thành tiền vượt giới hạn lưu trữ.');
    }
    return amount.toInt();
  }

  int utilityQuantity({required int previous, required int current}) {
    if (previous < 0 || current < previous) {
      throw const FormatException('Chỉ số điện nước không hợp lệ.');
    }
    return current - previous;
  }

  int total(Iterable<int> amounts) {
    var sum = BigInt.zero;
    for (final amount in amounts) {
      if (amount < 0) {
        throw const FormatException('Khoản phí không được âm.');
      }
      sum += BigInt.from(amount);
      if (sum > _maxFirestoreInteger) {
        throw const FormatException('Tổng hóa đơn vượt giới hạn lưu trữ.');
      }
    }
    return sum.toInt();
  }

  InvoiceUtilityCharge utilityCharge({required InvoiceUtilityCharge source}) {
    final quantity = utilityQuantity(
      previous: source.previousReading,
      current: source.currentReading,
    );
    final amount = lineAmount(quantity: quantity, unitPrice: source.unitPrice);
    return InvoiceUtilityCharge(
      type: source.type,
      readingId: source.readingId,
      rateId: source.rateId,
      previousReading: source.previousReading,
      currentReading: source.currentReading,
      unit: source.unit,
      unitPrice: source.unitPrice,
      quantity: quantity,
      amount: amount,
    );
  }
}
