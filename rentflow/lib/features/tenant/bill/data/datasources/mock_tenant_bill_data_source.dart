import '../../domain/entities/tenant_bill_invoice.dart';

/// Mock invoices linked to the Tenant demo contract (room A302, HD0018).
class MockTenantBillDataSource {
  static const _unpaidMonths = {6, 11};

  static String _two(int value) => value.toString().padLeft(2, '0');

  static final List<TenantBillInvoice> invoices = [
    for (var month = 11; month >= 6; month--)
      TenantBillInvoice(
        id: 'tenant-invoice-2026-${_two(month)}',
        code: 'INV${_two(month)}2026',
        tenantId: 'demo-tenant',
        period: DateTime(2026, month),
        roomCode: 'A302',
        propertyName: 'Nhà trọ An Phúc',
        createdAt: DateTime(2026, month, 17),
        dueDate: DateTime(2026, month, 28),
        status: _unpaidMonths.contains(month)
            ? TenantBillStatus.unpaid
            : TenantBillStatus.paid,
        lines: const [
          TenantBillLine(
            kind: TenantBillLineKind.rent,
            label: 'Tiền thuê phòng',
            amount: 4500000,
          ),
          TenantBillLine(
            kind: TenantBillLineKind.electricity,
            label: 'Tiền điện',
            detail: '120 kWh × 3.500 đ/kWh',
            amount: 420000,
          ),
          TenantBillLine(
            kind: TenantBillLineKind.water,
            label: 'Tiền nước',
            detail: '10 m³ × 25.000 đ/m³',
            amount: 250000,
          ),
          TenantBillLine(
            kind: TenantBillLineKind.service,
            label: 'Phí dịch vụ',
            detail: 'Phí vệ sinh, internet, rác...',
            amount: 50000,
          ),
        ],
      ),
  ];
}
