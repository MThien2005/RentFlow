import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../bill/domain/repositories/owner_bill_repository.dart';
import '../entities/revenue_report.dart';

class GetRevenueReport {
  const GetRevenueReport(this._repository);

  final OwnerBillRepository _repository;

  Future<({RevenueReport report, OwnerBillDirectory directory})> call(
    RevenuePeriod period, {
    String? propertyId,
  }) async {
    final directory = await _repository.getDirectory();
    final invoices = [
      for (final invoice in directory.invoices)
        if (propertyId == null || invoice.propertyId == propertyId) invoice,
    ];
    // An invoice belongs to the period its billing cycle starts in.
    List<OwnerInvoice> within(RevenuePeriod value) => [
      for (final invoice in invoices)
        if (value.contains(invoice.periodStart)) invoice,
    ];
    final current = within(period);
    final paid = current.where((invoice) => invoice.paid).toList();
    int sum(Iterable<OwnerInvoice> items) =>
        items.fold(0, (total, invoice) => total + invoice.total);

    final bySource = {
      for (final type in OwnerFeeType.values)
        type: paid.fold(0, (total, invoice) => total + invoice.amountOf(type)),
    };
    final byProperty = [
      for (final property in directory.properties)
        RevenueBreakdown(
          label: property.name,
          amount: sum(
            paid.where((invoice) => invoice.propertyId == property.id),
          ),
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final months = <DateTime>[];
    var cursor = DateTime(period.start.year, period.start.month);
    while (cursor.isBefore(period.end) && months.length < 12) {
      months.add(cursor);
      cursor = DateTime(cursor.year, cursor.month + 1);
    }
    final monthly = [
      for (final month in months)
        RevenueMonthPoint(
          month: month,
          amount: sum(
            invoices.where(
              (invoice) =>
                  invoice.paid &&
                  invoice.periodStart.year == month.year &&
                  invoice.periodStart.month == month.month,
            ),
          ),
        ),
    ];

    return (
      report: RevenueReport(
        period: period,
        collected: sum(paid),
        uncollected: sum(current.where((invoice) => !invoice.paid)),
        previousCollected: sum(within(period.previous).where((i) => i.paid)),
        bySource: bySource,
        byProperty: byProperty,
        monthly: monthly,
        invoiceCount: current.length,
      ),
      directory: directory,
    );
  }
}
