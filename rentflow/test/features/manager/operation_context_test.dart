import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/core/auth/operation_context.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';

void main() {
  ManagerAssignment assignment({
    ManagerStatus status = ManagerStatus.active,
    Set<ManagerPermission> permissions = const {ManagerPermission.services},
  }) => ManagerAssignment(
    id: 'manager-uid',
    ownerId: 'owner-uid',
    fullName: 'Manager',
    email: 'manager@example.com',
    phone: '',
    propertyId: 'property-a',
    propertyIds: const {'property-a'},
    permissions: permissions,
    status: status,
    createdAt: DateTime.utc(2026),
  );

  test('keeps owner data ownership separate from acting Manager UID', () {
    final context = OperationContext.manager(
      actorUid: 'manager-uid',
      assignment: assignment(),
    );

    expect(context.actorUid, 'manager-uid');
    expect(context.ownerUid, 'owner-uid');
    expect(context.canOperateOn('property-a', 'services'), isTrue);
    expect(context.canOperateOn('property-a', 'bills'), isFalse);
    expect(context.canOperateOn('property-b', 'services'), isFalse);
  });

  test('does not create an effective context from suspended assignment', () {
    expect(
      () => OperationContext.manager(
        actorUid: 'manager-uid',
        assignment: assignment(status: ManagerStatus.suspended),
      ),
      throwsStateError,
    );
  });

  test('old assignments do not implicitly gain newly added permissions', () {
    final context = OperationContext.manager(
      actorUid: 'manager-uid',
      assignment: assignment(permissions: const {ManagerPermission.bills}),
    );
    expect(context.canOperateOn('property-a', 'services'), isFalse);
    expect(context.canOperateOn('property-a', 'utilityReadings'), isFalse);
  });
}
