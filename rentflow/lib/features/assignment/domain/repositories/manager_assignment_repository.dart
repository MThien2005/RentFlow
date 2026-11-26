import '../entities/manager_assignment.dart';

abstract interface class ManagerAssignmentRepository {
  Future<ManagerDirectory> getDirectory(String ownerId);

  Future<ManagerAssignment?> getManager(String managerId);

  /// Creates the manager record and its assignment. Implementations must not
  /// report success unless the account and assignment were really stored.
  Future<ManagerAssignment> create(String ownerId, ManagerDraft draft);

  Future<ManagerAssignment> update(ManagerAssignment manager);
}
