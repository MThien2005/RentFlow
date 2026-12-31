import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/domain/services/invoice_rent_calculator.dart';

void main() {
  const calculator = InvoiceRentCalculator();

  test('full month charges the contract rent for every calendar month', () {
    for (final month in [
      DateTime.utc(2026, 1),
      DateTime.utc(2026, 2),
      DateTime.utc(2026, 4),
      DateTime.utc(2026, 12),
    ]) {
      final value = calculator.calculate(
        monthlyRent: 6500000,
        contractStart: DateTime.utc(2025, 1, 1),
        contractEnd: DateTime.utc(2027, 12, 31),
        period: month,
        method: RentCalculationMethod.fullMonth,
      );
      expect(value.amount, 6500000);
      expect(
        value.daysInPeriod,
        DateTime.utc(month.year, month.month + 1, 0).day,
      );
      expect(value.daysCharged, value.daysInPeriod);
    }
  });

  test('actual-day method handles inclusive start and end dates', () {
    final value = calculator.calculate(
      monthlyRent: 6500000,
      contractStart: DateTime.utc(2026, 12, 7),
      contractEnd: DateTime.utc(2026, 12, 31),
      period: DateTime.utc(2026, 12),
      method: RentCalculationMethod.actualDays,
    );
    expect(value.daysCharged, 25);
    expect(value.daysInPeriod, 31);
    expect(value.amount, 5241935);
    expect(value.activeStart, DateTime.utc(2026, 12, 7));
    expect(value.activeEnd, DateTime.utc(2026, 12, 31));
  });

  test('final settlement rent is prorated through actual move-out date', () {
    final value = calculator.calculate(
      monthlyRent: 6500000,
      contractStart: DateTime.utc(2026, 12, 1),
      contractEnd: DateTime.utc(2027, 11, 30),
      contractEndOverride: DateTime.utc(2026, 12, 7),
      period: DateTime.utc(2026, 12),
      method: RentCalculationMethod.actualDays,
    );
    expect(value.daysCharged, 7);
    expect(value.daysInPeriod, 31);
    expect(value.amount, 1467741);
    expect(value.activeEnd, DateTime.utc(2026, 12, 7));
    expect(
      calculator.suggestedMethod(
        contractStart: DateTime.utc(2026, 12, 1),
        contractEnd: DateTime.utc(2027, 11, 30),
        contractEndOverride: DateTime.utc(2026, 12, 7),
        period: DateTime.utc(2026, 12),
      ),
      RentCalculationMethod.actualDays,
    );
  });

  test(
    'December 24 through December 29 includes six days and defaults to actual days',
    () {
      final start = DateTime.utc(2026, 12, 24);
      final moveOut = DateTime.utc(2026, 12, 29);
      final period = DateTime.utc(2026, 12);
      final suggested = calculator.suggestedMethod(
        contractStart: start,
        contractEnd: DateTime.utc(2027, 12, 31),
        contractEndOverride: moveOut,
        period: period,
      );
      expect(suggested, RentCalculationMethod.actualDays);
      final actualDays = calculator.calculate(
        monthlyRent: 6500000,
        contractStart: start,
        contractEnd: DateTime.utc(2027, 12, 31),
        contractEndOverride: moveOut,
        period: period,
        method: suggested,
      );
      expect(actualDays.daysCharged, 6);
      expect(actualDays.daysInPeriod, 31);
      expect(actualDays.amount, 1258064);
      expect(actualDays.activeStart, start);
      expect(actualDays.activeEnd, moveOut);

      final ownerSelectedFullMonth = calculator.calculate(
        monthlyRent: 6500000,
        contractStart: start,
        contractEnd: DateTime.utc(2027, 12, 31),
        contractEndOverride: moveOut,
        period: period,
        method: RentCalculationMethod.fullMonth,
      );
      expect(ownerSelectedFullMonth.amount, 6500000);
    },
  );

  test('leap February counts 29 days and rounds down to whole VND', () {
    final value = calculator.calculate(
      monthlyRent: 6500000,
      contractStart: DateTime.utc(2028, 2, 5),
      contractEnd: DateTime.utc(2028, 2, 29),
      period: DateTime.utc(2028, 2),
      method: RentCalculationMethod.actualDays,
    );
    expect(value.daysCharged, 25);
    expect(value.daysInPeriod, 29);
    expect(value.amount, 5603448);
  });

  test(
    'same-month tenancy and 28/30/31 day periods are calculated correctly',
    () {
      final cases = [
        (DateTime.utc(2026, 2), DateTime.utc(2026, 2, 28), 28),
        (DateTime.utc(2026, 4), DateTime.utc(2026, 4, 30), 30),
        (DateTime.utc(2026, 1), DateTime.utc(2026, 1, 31), 31),
      ];
      for (final (period, contractEnd, daysInMonth) in cases) {
        final value = calculator.calculate(
          monthlyRent: 2800000,
          contractStart: DateTime.utc(period.year, period.month, 10),
          contractEnd: contractEnd,
          period: period,
          method: RentCalculationMethod.actualDays,
        );
        expect(value.daysInPeriod, daysInMonth);
        expect(value.daysCharged, daysInMonth - 9);
        expect(value.amount, 2800000 * (daysInMonth - 9) ~/ daysInMonth);
      }
    },
  );

  test('suggests actual days only for a partial month', () {
    expect(
      calculator.suggestedMethod(
        contractStart: DateTime.utc(2026, 12, 7),
        contractEnd: DateTime.utc(2027, 12, 31),
        period: DateTime.utc(2026, 12),
      ),
      RentCalculationMethod.actualDays,
    );
    expect(
      calculator.suggestedMethod(
        contractStart: DateTime.utc(2026, 12, 1),
        contractEnd: DateTime.utc(2027, 12, 31),
        period: DateTime.utc(2026, 12),
      ),
      RentCalculationMethod.fullMonth,
    );
  });

  test('rejects invalid contract periods and periods without overlap', () {
    expect(
      () => calculator.calculate(
        monthlyRent: 1000,
        contractStart: DateTime.utc(2026, 3, 1),
        contractEnd: DateTime.utc(2026, 2, 28),
        period: DateTime.utc(2026, 2),
        method: RentCalculationMethod.fullMonth,
      ),
      throwsFormatException,
    );
    expect(
      () => calculator.calculate(
        monthlyRent: 1000,
        contractStart: DateTime.utc(2026, 3, 1),
        contractEnd: DateTime.utc(2026, 3, 31),
        period: DateTime.utc(2026, 2),
        method: RentCalculationMethod.fullMonth,
      ),
      throwsFormatException,
    );
  });
}
