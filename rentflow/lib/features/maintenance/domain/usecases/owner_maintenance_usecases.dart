import '../entities/owner_repair_request.dart';
import '../repositories/owner_maintenance_repository.dart';

class GetOwnerRepairs {
  const GetOwnerRepairs(this._repository);

  final OwnerMaintenanceRepository _repository;

  Future<OwnerRepairDirectory> call() => _repository.getDirectory();
}

class GetOwnerRepair {
  const GetOwnerRepair(this._repository);

  final OwnerMaintenanceRepository _repository;

  Future<OwnerRepairRequest?> call(String requestId) =>
      _repository.getRequest(requestId);
}

/// Owners move a request forward (open → in progress → completed) or reject
/// it; finished requests are final.
class UpdateOwnerRepairStatus {
  const UpdateOwnerRepairStatus(this._repository);

  final OwnerMaintenanceRepository _repository;

  Future<void> call(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) => _repository.updateStatus(
    requestId,
    status,
    resolutionNote: resolutionNote,
  );
}
