enum OwnerTaskKind { unpaidInvoices, maintenance, expiringContracts }

class OwnerTask {
  const OwnerTask({
    required this.kind,
    required this.title,
    required this.summary,
    required this.count,
    required this.status,
  });

  final OwnerTaskKind kind;
  final String title;
  final String summary;
  final int count;
  final String status;
}

class OwnerDashboardSnapshot {
  const OwnerDashboardSnapshot({
    required this.propertyCount,
    required this.roomCount,
    required this.occupiedRoomCount,
    required this.vacantRoomCount,
    required this.monthlyRevenueVnd,
    required this.totalRevenueVnd,
    required this.growthPercent,
    required this.revenueTrendVnd,
    required this.unreadNotifications,
    required this.tasks,
  });

  final int propertyCount;
  final int roomCount;
  final int occupiedRoomCount;
  final int vacantRoomCount;
  final int monthlyRevenueVnd;
  final int? totalRevenueVnd;
  final double growthPercent;
  final List<int> revenueTrendVnd;
  final int unreadNotifications;
  final List<OwnerTask> tasks;

  int get openTaskCount => tasks.fold(0, (total, task) => total + task.count);
}
