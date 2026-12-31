import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

void main() {
  RoomDetail detail({
    RoomStatus status = RoomStatus.occupied,
    bool archived = false,
    PropertyStatus propertyStatus = PropertyStatus.active,
    ContractRecord? contract,
    TenantRecord? tenant,
    List<InvoiceRecord> invoices = const [],
    bool inconsistent = false,
    bool tenancyLoaded = true,
  }) {
    final now = DateTime.now();
    return RoomDetail(
      room: RoomRecord(
        id: 'room-p301',
        code: 'P301',
        propertyId: 'property-tqb',
        floor: 3,
        areaSqm: 25,
        rentVnd: 6500000,
        type: 'STANDARD',
        status: status,
        photoAsset: '',
        archived: archived,
      ),
      property: PropertyRecord(
        id: 'property-tqb',
        name: 'TQB',
        address: '',
        ownerId: 'owner-uid',
        floorCount: 3,
        createdAt: now,
        status: propertyStatus,
        photoAssets: const [],
      ),
      tenant: tenant,
      contract: contract,
      invoices: invoices,
      utilityReadings: const [],
      repairRequests: const [],
      businessDataAvailable: false,
      tenancyDataAvailable: tenancyLoaded,
      tenancyInconsistent: inconsistent,
    );
  }

  ContractRecord currentContract({DateTime? start, DateTime? end}) {
    final now = DateTime.now();
    return ContractRecord(
      id: 'contract-p301',
      roomId: 'room-p301',
      tenantId: 'tenant-profile',
      startDate: start ?? DateTime(now.year, now.month, 1),
      endDate: end ?? DateTime(now.year, now.month + 1, 0),
      depositVnd: 0,
      monthlyRentVnd: 6500000,
    );
  }

  TenantRecord tenant({String? id, String? roomId, String? userId}) =>
      TenantRecord(
        id: id ?? 'tenant-profile',
        fullName: 'Tenant',
        phone: '',
        roomId: roomId ?? 'room-p301',
        userDocumentId: userId,
      );

  InvoiceRecord invoice({required String contractId}) {
    final now = DateTime.now();
    return InvoiceRecord(
      id: 'invoice-$contractId',
      roomId: 'room-p301',
      contractId: contractId,
      amountVnd: 100000,
      billingPeriod: '${now.month.toString().padLeft(2, '0')}/${now.year}',
      dueDate: now,
      status: InvoiceStatus.unpaid,
    );
  }

  test(
    'occupied room with a valid contract accepts linked or unlinked Tenant',
    () {
      expect(
        detail(
          contract: currentContract(),
          tenant: tenant(userId: 'user-1'),
        ).canCreateInvoice,
        isTrue,
      );
      expect(
        detail(contract: currentContract(), tenant: tenant()).canCreateInvoice,
        isTrue,
      );
    },
  );

  test('room without valid tenancy has an explicit reason', () {
    final vacantRoom = detail(
      status: RoomStatus.vacant,
      contract: currentContract(),
      tenant: tenant(),
    );
    expect(vacantRoom.canCreateInvoice, isFalse);
    expect(
      vacantRoom.invoiceEligibilityReason,
      'Phòng chưa có hợp đồng thuê hợp lệ.',
    );

    final maintenanceRoom = detail(
      status: RoomStatus.maintenance,
      contract: currentContract(),
      tenant: tenant(),
    );
    expect(maintenanceRoom.canCreateInvoice, isFalse);
    expect(
      maintenanceRoom.invoiceEligibilityReason,
      'Phòng đang bảo trì; không thể tạo hóa đơn định kỳ.',
    );

    final noContract = detail(tenant: tenant());
    expect(noContract.canCreateInvoice, isFalse);
    expect(
      noContract.invoiceEligibilityReason,
      'Phòng chưa có hợp đồng hợp lệ.',
    );

    final inconsistent = detail(
      contract: currentContract(),
      tenant: tenant(),
      inconsistent: true,
    );
    expect(inconsistent.canCreateInvoice, isFalse);
    expect(inconsistent.invoiceEligibilityReason, contains('chưa khớp'));
  });

  test('room without a matching Tenant profile cannot create an invoice', () {
    final current = currentContract();
    final missingTenant = detail(contract: current);
    expect(missingTenant.canCreateInvoice, isFalse);
    expect(
      missingTenant.invoiceEligibilityReason,
      'Phòng chưa có hồ sơ người thuê; không thể tạo hóa đơn.',
    );

    final mismatchedTenant = detail(
      contract: current,
      tenant: tenant(id: 'another-tenant'),
    );
    expect(mismatchedTenant.canCreateInvoice, isFalse);
    expect(
      mismatchedTenant.invoiceEligibilityReason,
      contains('không khớp hợp đồng'),
    );
  });

  test('archived property and room cannot create an invoice', () {
    final archivedRoom = detail(
      archived: true,
      contract: currentContract(),
      tenant: tenant(),
    );
    expect(archivedRoom.canCreateInvoice, isFalse);
    expect(archivedRoom.invoiceEligibilityReason, 'Phòng đã được lưu trữ.');

    final archivedProperty = detail(
      propertyStatus: PropertyStatus.inactive,
      contract: currentContract(),
      tenant: tenant(),
    );
    expect(archivedProperty.canCreateInvoice, isFalse);
    expect(
      archivedProperty.invoiceEligibilityReason,
      contains('ngừng hoạt động'),
    );
  });

  test(
    'contract outside the current billing period cannot create an invoice',
    () {
      final previousMonth = DateTime(
        DateTime.now().year,
        DateTime.now().month - 1,
      );
      final oldContract = currentContract(
        start: previousMonth,
        end: DateTime(previousMonth.year, previousMonth.month + 1, 0),
      );
      final result = detail(contract: oldContract, tenant: tenant());
      expect(result.canCreateInvoice, isFalse);
      expect(result.invoiceEligibilityReason, contains('kỳ hiện tại'));
    },
  );

  test('only an invoice for the current contract blocks room creation', () {
    final current = currentContract();
    expect(
      detail(
        contract: current,
        tenant: tenant(),
        invoices: [invoice(contractId: 'previous-contract')],
      ).canCreateInvoice,
      isTrue,
    );
    expect(
      detail(
        contract: current,
        tenant: tenant(),
        invoices: [invoice(contractId: current.id)],
      ).invoiceEligibilityReason,
      'Hợp đồng này đã có hóa đơn trong kỳ hiện tại.',
    );
  });
}
