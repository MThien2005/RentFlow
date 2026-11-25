import '../../domain/entities/owner_dashboard_snapshot.dart';

sealed class OwnerDashboardState {
  const OwnerDashboardState();
}

final class OwnerDashboardLoading extends OwnerDashboardState {
  const OwnerDashboardLoading();
}

final class OwnerDashboardLoaded extends OwnerDashboardState {
  const OwnerDashboardLoaded(this.snapshot);

  final OwnerDashboardSnapshot snapshot;
}

final class OwnerDashboardFailure extends OwnerDashboardState {
  const OwnerDashboardFailure(this.message);

  final String message;
}
