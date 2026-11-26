import '../../../bill/domain/entities/owner_invoice.dart';

enum RevenuePeriodKind { thisMonth, lastMonth, thisYear, custom }

class RevenuePeriod {
  const RevenuePeriod({required this.start, required this.end});

  /// Inclusive start, exclusive end.
  final DateTime start;
  final DateTime end;

  bool contains(DateTime value) =>
      !value.isBefore(start) && value.isBefore(end);

  /// The span of equal length immediately before this one.
  RevenuePeriod get previous {
    final isMonthAligned =
        start.day == 1 && end.day == 1 && end.difference(start).inDays <= 31;
    if (isMonthAligned) {
      return RevenuePeriod(
        start: DateTime(start.year, start.month - 1),
        end: start,
      );
    }
    if (start.month == 1 && start.day == 1 && end.month == 1 && end.day == 1) {
      return RevenuePeriod(
        start: DateTime(start.year - (end.year - start.year)),
        end: start,
      );
    }
    return RevenuePeriod(
      start: start.subtract(end.difference(start)),
      end: start,
    );
  }
}

class RevenueBreakdown {
  const RevenueBreakdown({required this.label, required this.amount});

  final String label;
  final int amount;
}

class RevenueMonthPoint {
  const RevenueMonthPoint({required this.month, required this.amount});

  final DateTime month;
  final int amount;
}

class RevenueReport {
  const RevenueReport({
    required this.period,
    required this.collected,
    required this.uncollected,
    required this.previousCollected,
    required this.bySource,
    required this.byProperty,
    required this.monthly,
    required this.invoiceCount,
  });

  final RevenuePeriod period;

  /// Sum of paid invoices only.
  final int collected;

  /// Unpaid and overdue invoices; never counted as revenue.
  final int uncollected;
  final int previousCollected;
  final Map<OwnerFeeType, int> bySource;
  final List<RevenueBreakdown> byProperty;
  final List<RevenueMonthPoint> monthly;
  final int invoiceCount;

  /// Null when the previous period has no revenue to compare with.
  double? get changePercent => previousCollected == 0
      ? null
      : (collected - previousCollected) / previousCollected * 100;
}
