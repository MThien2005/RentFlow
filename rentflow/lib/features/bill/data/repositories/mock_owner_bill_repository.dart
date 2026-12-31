import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/owner_invoice.dart';
import '../../domain/repositories/owner_bill_repository.dart';

/// Reads invoices from the shared room inventory.
///
/// The inventory stores one total per invoice, so the `InvoiceDetails` lines
/// are derived from it deterministically: rent comes from the room, the
/// remainder is split into electricity, water and service lines.
class MockOwnerBillRepository implements OwnerBillRepository {
  MockOwnerBillRepository({required RoomRepository roomRepository})
    : _roomRepository = roomRepository;

  static const _electricityUnit = 3500;
  static const _waterUnit = 15000;

  final RoomRepository _roomRepository;

  @override
  Future<OwnerBillDirectory> getDirectory() async {
    final inventory = await _roomRepository.getInventory();
    final invoices = [
      for (final record in inventory.invoices)
        if (_build(record, inventory) case final invoice?) invoice,
    ]..sort((a, b) => b.periodStart.compareTo(a.periodStart));
    return OwnerBillDirectory(
      invoices: invoices,
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async {
    final inventory = await _roomRepository.getInventory();
    for (final record in inventory.invoices) {
      if (record.id == invoiceId) return _build(record, inventory);
    }
    return null;
  }

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) async* {
    yield await getInvoice(invoiceId);
  }

  @override
  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {
    throw const OwnerBillException(
      'Xóa hóa đơn chỉ khả dụng với dữ liệu Firestore.',
    );
  }

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {
    final invoice = await getInvoice(invoiceId);
    if (invoice == null || amount != invoice.remaining) {
      throw const OwnerBillException(
        'Mock hóa đơn chỉ hỗ trợ thanh toán đủ số dư.',
      );
    }
    try {
      await _roomRepository.markInvoicePaid(invoiceId);
    } on StateError catch (error) {
      throw OwnerBillException(error.message);
    }
  }

  OwnerInvoice? _build(InvoiceRecord record, RoomInventory inventory) {
    final room = _first(inventory.rooms, (r) => r.id == record.roomId);
    if (room == null) return null;
    final property = _first(
      inventory.properties,
      (p) => p.id == room.propertyId,
    );
    final contract = _first(
      inventory.contracts,
      (c) => c.id == record.contractId,
    );
    final tenant = contract == null
        ? null
        : _first(inventory.tenants, (t) => t.id == contract.tenantId);
    final parts = record.billingPeriod.split('/');
    final month = int.tryParse(parts.first) ?? record.dueDate.month;
    final year = int.tryParse(parts.last) ?? record.dueDate.year;
    final readings = inventory.utilityReadings
        .where((reading) => reading.roomId == room.id)
        .toList();
    final readingId = readings.isEmpty ? null : readings.last.id;
    return OwnerInvoice(
      id: record.id,
      contractId: record.contractId,
      tenantName: tenant?.fullName ?? 'Chưa có người thuê',
      roomCode: room.code,
      propertyId: room.propertyId,
      propertyName: property?.name ?? '',
      periodStart: DateTime(year, month, 1),
      periodEnd: DateTime(year, month + 1, 0),
      createdAt: DateTime(year, month, 1),
      dueDate: record.dueDate,
      paid: record.status == InvoiceStatus.paid,
      paidAt: record.paidAt,
      lines: record.charges.isEmpty
          ? _lines(record.amountVnd, room.rentVnd, readingId)
          : [
              for (final charge in record.charges)
                OwnerInvoiceLine(
                  feeType: switch (charge.type) {
                    InvoiceChargeType.rent => OwnerFeeType.rent,
                    InvoiceChargeType.electricity => OwnerFeeType.electricity,
                    InvoiceChargeType.water => OwnerFeeType.water,
                    InvoiceChargeType.service => OwnerFeeType.service,
                    InvoiceChargeType.other => OwnerFeeType.other,
                  },
                  description: charge.description,
                  quantity: charge.quantity,
                  unitPrice: charge.unitPrice,
                  amount: charge.amount,
                  serviceId: charge.serviceId,
                  utilityReadingId: charge.utilityReadingId,
                ),
            ],
    );
  }

  List<OwnerInvoiceLine> _lines(int total, int rent, String? readingId) {
    final extra = total - rent;
    if (extra <= 0) {
      return [_line(OwnerFeeType.rent, 'Tiền thuê phòng', 1, total)];
    }
    final kwh = (extra * .6 / _electricityUnit).round();
    final cubic = (extra * .24 / _waterUnit).round();
    final electricity = kwh * _electricityUnit;
    final water = cubic * _waterUnit;
    final service = extra - electricity - water;
    return [
      _line(OwnerFeeType.rent, 'Tiền thuê phòng', 1, rent),
      OwnerInvoiceLine(
        feeType: OwnerFeeType.electricity,
        description: 'Tiền điện ($kwh kWh)',
        quantity: kwh,
        unitPrice: _electricityUnit,
        amount: electricity,
        utilityReadingId: readingId,
      ),
      OwnerInvoiceLine(
        feeType: OwnerFeeType.water,
        description: 'Tiền nước ($cubic m³)',
        quantity: cubic,
        unitPrice: _waterUnit,
        amount: water,
        utilityReadingId: readingId,
      ),
      if (service > 0) _line(OwnerFeeType.service, 'Phí dịch vụ', 1, service),
    ];
  }

  OwnerInvoiceLine _line(
    OwnerFeeType type,
    String description,
    int quantity,
    int amount,
  ) => OwnerInvoiceLine(
    feeType: type,
    description: description,
    quantity: quantity,
    unitPrice: amount ~/ quantity,
    amount: amount,
  );

  T? _first<T>(Iterable<T> values, bool Function(T) test) {
    for (final value in values) {
      if (test(value)) return value;
    }
    return null;
  }
}
