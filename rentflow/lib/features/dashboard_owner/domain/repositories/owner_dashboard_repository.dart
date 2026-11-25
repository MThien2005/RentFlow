import '../entities/owner_dashboard_snapshot.dart';

abstract interface class OwnerDashboardRepository {
  Future<OwnerDashboardSnapshot> getSnapshot();
}
