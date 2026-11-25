import '../../domain/entities/owner_dashboard_snapshot.dart';
import '../../domain/repositories/owner_dashboard_repository.dart';
import '../datasources/mock_owner_dashboard_data_source.dart';

class MockOwnerDashboardRepository implements OwnerDashboardRepository {
  MockOwnerDashboardRepository({MockOwnerDashboardDataSource? dataSource})
    : _dataSource = dataSource ?? MockOwnerDashboardDataSource();

  final MockOwnerDashboardDataSource _dataSource;

  @override
  Future<OwnerDashboardSnapshot> getSnapshot() => _dataSource.fetchSnapshot();
}
