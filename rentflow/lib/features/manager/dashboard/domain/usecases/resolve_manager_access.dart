import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../assignment/domain/repositories/manager_assignment_repository.dart';
import '../entities/manager_access.dart';

/// Loads the current assignment on every call so a revoked or suspended
/// Manager loses access as soon as the next screen opens.
class ResolveManagerAccess {
  const ResolveManagerAccess(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAccessResult> call(String managerId) async {
    final assignment = await _repository.getManager(managerId);
    if (assignment == null) {
      return const ManagerAccessDenied(ManagerAccessDenial.notFound);
    }
    switch (assignment.status) {
      case ManagerStatus.pending:
        return const ManagerAccessDenied(ManagerAccessDenial.pending);
      case ManagerStatus.suspended:
        return const ManagerAccessDenied(ManagerAccessDenial.suspended);
      case ManagerStatus.active:
        break;
    }
    final directory = await _repository.getDirectory(assignment.ownerId);
    final property = directory.properties
        .where((p) => p.id == assignment.propertyId)
        .firstOrNull;
    if (property == null) {
      return const ManagerAccessDenied(ManagerAccessDenial.noProperty);
    }
    return ManagerAccessGranted(
      ManagerAccess(assignment: assignment, propertyName: property.name),
    );
  }
}
