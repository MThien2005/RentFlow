import '../entities/owner_repair_request.dart';

abstract interface class OwnerMaintenanceRepository {
  Future<OwnerRepairDirectory> getDirectory();

  Future<OwnerRepairRequest?> getRequest(String requestId);

  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  });
}
