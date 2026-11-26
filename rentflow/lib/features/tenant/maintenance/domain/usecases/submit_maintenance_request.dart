import '../entities/tenant_maintenance.dart';
import '../repositories/tenant_maintenance_repository.dart';

class SubmitMaintenanceRequest {
  const SubmitMaintenanceRequest(this._repository);
  final TenantMaintenanceRepository _repository;

  Future<String> call(MaintenanceRequestDraft draft) {
    final description = draft.description.trim();
    if (description.isEmpty ||
        description.length > MaintenanceRequestDraft.maxDescriptionLength ||
        draft.imagePaths.length > MaintenanceRequestDraft.maxImages) {
      throw const MaintenanceSubmissionException(
        'Nội dung yêu cầu không hợp lệ.',
      );
    }
    return _repository.submit(draft);
  }
}
