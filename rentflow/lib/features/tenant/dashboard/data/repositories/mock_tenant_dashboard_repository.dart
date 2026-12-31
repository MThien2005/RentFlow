import '../../domain/entities/tenant_dashboard.dart';
import '../../domain/repositories/tenant_dashboard_repository.dart';

class MockTenantDashboardRepository implements TenantDashboardRepository {
  static const _property = TenantProperty(
    id: 'tenant-property-a',
    name: 'Nhà trọ An Phúc',
    address: '123 Lê Lợi, P. Hòa Bình, Q. Ninh Kiều',
  );
  static const _room = TenantRoom(
    id: 'tenant-room-a302',
    propertyId: 'tenant-property-a',
    number: 'A302',
    photoAsset: 'assets/images/room_sample.png',
  );
  static final _contract = TenantContract(
    id: 'tenant-contract-a302',
    code: 'HD0018',
    tenantId: 'demo-tenant',
    roomId: 'tenant-room-a302',
    startDate: DateTime(2026),
    endDate: DateTime(2026, 12, 31),
  );
  static final _invoice = TenantInvoice(
    id: 'tenant-invoice-a302',
    contractId: 'tenant-contract-a302',
    amount: 2450000,
    period: DateTime(2026, 1),
    dueDate: DateTime(2026, 1, 10),
  );

  @override
  Future<TenantDashboard?> getDashboard(String tenantId) async {
    if (tenantId != _contract.tenantId ||
        _contract.roomId != _room.id ||
        _room.propertyId != _property.id ||
        _invoice.contractId != _contract.id) {
      return null;
    }
    return TenantDashboard(
      property: _property,
      room: _room,
      contract: _contract,
      invoice: _invoice,
      unreadNotifications: 1,
      isDemoData: true,
    );
  }

  @override
  Future<List<TenantDashboard>> getDashboards(String userDocumentId) async {
    final dashboard = await getDashboard(userDocumentId);
    return dashboard == null ? const [] : [dashboard];
  }

  @override
  Future<bool> hasLinkedProfile(String userDocumentId) async =>
      userDocumentId == 'demo-tenant';
}
