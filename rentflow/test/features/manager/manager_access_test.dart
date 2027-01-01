import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/bill/data/repositories/mock_owner_bill_repository.dart';
import 'package:rentflow/features/manager/bill/data/manager_bill_repository.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/manager/dashboard/domain/usecases/resolve_manager_access.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';

void main() {
  late MockRoomRepository rooms;
  late MockManagerAssignmentRepository assignments;

  setUp(() {
    rooms = MockRoomRepository(dataSource: MockRoomDataSource());
    assignments = MockManagerAssignmentRepository(roomRepository: rooms);
  });

  test('active manager is granted, suspended or unknown is denied', () async {
    final resolve = ResolveManagerAccess(assignments);
    final granted = await resolve('manager-1');
    expect(granted, isA<ManagerAccessGranted>());
    final access = (granted as ManagerAccessGranted).access;
    expect(access.can(ManagerPermission.bills), isTrue);
    expect(access.can(ManagerPermission.revenue), isFalse);
    expect(await resolve('manager-3'), isA<ManagerAccessDenied>());
    expect(await resolve('nobody'), isA<ManagerAccessDenied>());
  });

  test('bill repository only returns the assigned property', () async {
    final granted =
        await ResolveManagerAccess(assignments)('manager-1')
            as ManagerAccessGranted;
    final repository = ManagerBillRepository(
      MockOwnerBillRepository(roomRepository: rooms),
      granted.access,
    );
    final directory = await repository.getDirectory();
    expect(directory.invoices, isNotEmpty);
    expect(
      directory.invoices.every(
        (invoice) => invoice.propertyId == granted.access.propertyId,
      ),
      isTrue,
    );
  });

  test('missing permission blocks the data layer, not just the UI', () async {
    final granted =
        await ResolveManagerAccess(assignments)('manager-2')
            as ManagerAccessGranted;
    final repository = ManagerBillRepository(
      MockOwnerBillRepository(roomRepository: rooms),
      granted.access,
    );
    await expectLater(
      repository.getDirectory(),
      throwsA(isA<ManagerException>()),
    );
  });

  test('utility reading permission independently grants room lookup', () {
    final assignment = ManagerAssignment(
      id: 'manager-utility',
      ownerId: 'owner-1',
      fullName: 'Utility Manager',
      email: 'manager@example.invalid',
      phone: '',
      propertyId: 'property-1',
      propertyIds: const {'property-1'},
      permissions: const {ManagerPermission.utilityReadings},
      status: ManagerStatus.active,
      createdAt: DateTime.utc(2026),
    );
    final access = ManagerAccess(
      assignment: assignment,
      propertyName: 'Assigned property',
    );

    expect(access.canReadRoomRecords, isTrue);
    expect(access.can(ManagerPermission.rooms), isFalse);
    expect(
      access.canForProperty(
        ManagerPermission.utilityReadings,
        'unassigned-property',
      ),
      isFalse,
    );
  });
}
