import '../entities/invoice_creation.dart';

/// Produces immutable, calendar-day rent snapshots for one monthly invoice.
class InvoiceRentCalculation {
  const InvoiceRentCalculation({
    required this.monthlyRent,
    required this.method,
    required this.periodStart,
    required this.periodEnd,
    required this.activeStart,
    required this.activeEnd,
    required this.daysInPeriod,
    required this.daysCharged,
    required this.amount,
  });

  final int monthlyRent;
  final RentCalculationMethod method;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime activeStart;
  final DateTime activeEnd;
  final int daysInPeriod;
  final int daysCharged;
  final int amount;

  String get formula => method == RentCalculationMethod.fullMonth
      ? '$monthlyRent'
      : '$monthlyRent × $daysCharged ÷ $daysInPeriod';
}

class InvoiceRentCalculator {
  const InvoiceRentCalculator();

  DateTime _vietnamDate(DateTime value) {
    final local = value.toUtc().add(const Duration(hours: 7));
    return DateTime.utc(local.year, local.month, local.day);
  }

  InvoiceRentCalculation calculate({
    required int monthlyRent,
    required DateTime contractStart,
    required DateTime contractEnd,
    required DateTime period,
    required RentCalculationMethod method,
    DateTime? contractEndOverride,
  }) {
    if (monthlyRent < 0) {
      throw const FormatException('Giá thuê hợp đồng không hợp lệ.');
    }
    final start = DateTime.utc(period.year, period.month);
    final end = DateTime.utc(period.year, period.month + 1, 0);
    final contractFirst = _vietnamDate(contractStart);
    final contractLast = contractEndOverride == null
        ? _vietnamDate(contractEnd)
        : (_vietnamDate(contractEnd).isBefore(_vietnamDate(contractEndOverride))
              ? _vietnamDate(contractEnd)
              : _vietnamDate(contractEndOverride));
    if (contractLast.isBefore(contractFirst)) {
      throw const FormatException('Thời hạn hợp đồng không hợp lệ.');
    }
    final activeStart = contractFirst.isAfter(start) ? contractFirst : start;
    final activeEnd = contractLast.isBefore(end) ? contractLast : end;
    if (activeEnd.isBefore(activeStart)) {
      throw const FormatException('Hợp đồng không có thời gian thuê trong kỳ.');
    }
    final periodDays = end.day;
    final chargedDays = activeEnd.difference(activeStart).inDays + 1;
    final amount = method == RentCalculationMethod.fullMonth
        ? monthlyRent
        : (BigInt.from(monthlyRent) *
                  BigInt.from(chargedDays) ~/
                  BigInt.from(periodDays))
              .toInt();
    return InvoiceRentCalculation(
      monthlyRent: monthlyRent,
      method: method,
      periodStart: start,
      periodEnd: end,
      activeStart: activeStart,
      activeEnd: activeEnd,
      daysInPeriod: periodDays,
      daysCharged: chargedDays,
      amount: amount,
    );
  }

  RentCalculationMethod suggestedMethod({
    required DateTime contractStart,
    required DateTime contractEnd,
    required DateTime period,
    DateTime? contractEndOverride,
  }) {
    final calculation = calculate(
      monthlyRent: 0,
      contractStart: contractStart,
      contractEnd: contractEnd,
      period: period,
      method: RentCalculationMethod.actualDays,
      contractEndOverride: contractEndOverride,
    );
    return calculation.daysCharged < calculation.daysInPeriod
        ? RentCalculationMethod.actualDays
        : RentCalculationMethod.fullMonth;
  }
}
