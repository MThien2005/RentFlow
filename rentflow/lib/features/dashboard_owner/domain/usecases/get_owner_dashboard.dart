import '../entities/owner_dashboard_snapshot.dart';
import '../repositories/owner_dashboard_repository.dart';

class GetOwnerDashboard {
  const GetOwnerDashboard(this._repository);

  final OwnerDashboardRepository _repository;

  Future<OwnerDashboardSnapshot> call() => _repository.getSnapshot();
}
