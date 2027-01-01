import '../../../../assignment/domain/repositories/manager_assignment_repository.dart';
import '../entities/manager_access.dart';
import 'resolve_manager_access.dart';

class WatchManagerAccess {
  WatchManagerAccess(ManagerAssignmentRepository repository)
    : _repository = repository,
      _resolve = ResolveManagerAccess(repository);

  final ManagerAssignmentRepository _repository;
  final ResolveManagerAccess _resolve;

  Stream<ManagerAccessResult> call(String managerId) =>
      _repository.watchManager(managerId).asyncMap(_resolve.resolve);
}
