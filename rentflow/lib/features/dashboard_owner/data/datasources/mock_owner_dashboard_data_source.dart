import '../../domain/entities/owner_dashboard_snapshot.dart';

class MockOwnerDashboardDataSource {
  Future<OwnerDashboardSnapshot> fetchSnapshot() async {
    return const OwnerDashboardSnapshot(
      propertyCount: 3,
      roomCount: 24,
      occupiedRoomCount: 20,
      vacantRoomCount: 4,
      monthlyRevenueVnd: 45000000,
      // No cumulative total was supplied, so the UI labels it as unavailable.
      totalRevenueVnd: null,
      growthPercent: 12.5,
      revenueTrendVnd: [
        18000000,
        22000000,
        21000000,
        29000000,
        27000000,
        36000000,
        45000000,
      ],
      unreadNotifications: 1,
      tasks: [
        OwnerTask(
          kind: OwnerTaskKind.unpaidInvoices,
          title: 'Hóa đơn chưa thanh toán',
          summary: '4 hóa đơn  ·  Tổng 14.400.000 đ',
          count: 4,
          status: 'Cần xử lý',
        ),
        OwnerTask(
          kind: OwnerTaskKind.vacantRooms,
          title: 'Phòng trống',
          summary: '4 phòng cần tạo hợp đồng',
          count: 4,
          status: 'Tạo hợp đồng',
        ),
        OwnerTask(
          kind: OwnerTaskKind.expiringContracts,
          title: 'Hợp đồng sắp hết hạn',
          summary: '1 hợp đồng  ·  Còn 7 ngày',
          count: 1,
          status: 'Sắp hết hạn',
        ),
      ],
    );
  }
}
