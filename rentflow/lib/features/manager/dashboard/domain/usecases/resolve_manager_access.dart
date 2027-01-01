import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../assignment/domain/repositories/manager_assignment_repository.dart';
import '../entities/manager_access.dart';

/// Loads the current assignment on every call so a revoked or suspended
/// Manager loses access as soon as the next screen opens.
class ResolveManagerAccess {
  const ResolveManagerAccess(this._repository);

  final ManagerAssignmentRepository _repository;

  Future<ManagerAccessResult> call(String managerId) async =>
      resolve(await _repository.getManager(managerId));

  Future<ManagerAccessResult> resolve(ManagerAssignment? assignment) async {
    if (assignment == null) {
      return const ManagerAccessDenied(ManagerAccessDenial.notFound);
    }
    switch (assignment.status) {
      case ManagerStatus.pending:
        return const ManagerAccessDenied(ManagerAccessDenial.pending);
      case ManagerStatus.suspended:
        return const ManagerAccessDenied(ManagerAccessDenial.suspended);
      case ManagerStatus.revoked:
        return const ManagerAccessDenied(ManagerAccessDenial.revoked);
      case ManagerStatus.active:
        break;
    }
    final directory = await _repository.getDirectory(assignment.ownerId);
    final assignedProperties = directory.properties
        .where(
          (property) => assignment.assignedPropertyIds.contains(property.id),
        )
        .toList(growable: false);
    if (assignedProperties.isEmpty) {
      return const ManagerAccessDenied(ManagerAccessDenial.noProperty);
    }
    return ManagerAccessGranted(
      ManagerAccess(
        assignment: assignment,
        propertyName: assignedProperties
            .map((property) => property.name)
            .join(', '),
      ),
    );
  }
}
