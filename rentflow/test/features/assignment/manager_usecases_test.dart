import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/assignment/domain/usecases/manager_usecases.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';

void main() {
  const owner = AuthUser(
    id: 'owner-user-document',
    username: 'admin123',
    displayName: 'Owner',
    role: UserRole.owner,
    authUid: 'demo-owner',
  );
  const manager = AuthUser(
    id: 'manager-1',
    username: 'nam',
    displayName: 'Nam',
    role: UserRole.tenant,
  );

  late MockManagerAssignmentRepository repository;

  setUp(() {
    repository = MockManagerAssignmentRepository(
      roomRepository: MockRoomRepository(dataSource: MockRoomDataSource()),
    );
  });

  test('only the owner can change permissions, never the manager', () async {
    final update = UpdateManagerPermissions(repository);
    await expectLater(
      update(manager, 'manager-1', {ManagerPermission.revenue}),
      throwsA(isA<ManagerException>()),
    );
    final saved = await update(owner, 'manager-1', {ManagerPermission.revenue});
    expect(saved.permissions, {ManagerPermission.revenue});
  });

  test('new managers stay pending and have no effective access', () async {
    final directory = await GetManagers(repository)(owner);
    final propertyId = directory.properties.first.id;
    final created = await CreateManager(repository)(
      owner,
      ManagerDraft(
        fullName: 'Nguyễn Văn B',
        email: 'b@example.com',
        propertyId: propertyId,
        permissions: {ManagerPermission.rooms},
      ),
    );
    expect(created.status, ManagerStatus.pending);
    expect(
      await CheckManagerAccess(repository)(
        created.id,
        propertyId,
        ManagerPermission.rooms,
      ),
      isFalse,
    );
  });

  test(
    'access is limited to the assigned property and granted permission',
    () async {
      final directory = await GetManagers(repository)(owner);
      final access = CheckManagerAccess(repository);
      final assigned = directory.managers.first.propertyId;
      final other = directory.properties.firstWhere((p) => p.id != assigned).id;
      expect(
        await access('manager-1', assigned, ManagerPermission.rooms),
        isTrue,
      );
      expect(
        await access('manager-1', assigned, ManagerPermission.revenue),
        isFalse,
      );
      expect(
        await access('manager-1', other, ManagerPermission.rooms),
        isFalse,
      );
      await SetManagerStatus(repository)(
        owner,
        'manager-1',
        ManagerStatus.suspended,
      );
      expect(
        await access('manager-1', assigned, ManagerPermission.rooms),
        isFalse,
      );
    },
  );

  test(
    'Owner can revoke a pending invitation and an active assignment',
    () async {
      final directory = await GetManagers(repository)(owner);
      final propertyId = directory.properties.first.id;
      final invitation = await CreateManager(repository)(
        owner,
        ManagerDraft(
          fullName: 'Nguyễn Văn B',
          email: 'new-manager@example.com',
          propertyId: propertyId,
          permissions: {ManagerPermission.rooms},
        ),
      );
      final revoke = SetManagerStatus(repository);
      final revokedInvitation = await revoke(
        owner,
        invitation.id,
        ManagerStatus.revoked,
      );
      expect(revokedInvitation.status, ManagerStatus.revoked);

      final revokedAssignment = await revoke(
        owner,
        'manager-1',
        ManagerStatus.revoked,
      );
      expect(revokedAssignment.status, ManagerStatus.revoked);
      expect(
        await CheckManagerAccess(repository)(
          'manager-1',
          directory.managers.first.propertyId,
          ManagerPermission.rooms,
        ),
        isFalse,
      );
    },
  );

  test('rejects invalid email and duplicate email', () async {
    final create = CreateManager(repository);
    await expectLater(
      create(
        owner,
        const ManagerDraft(fullName: 'An', email: 'x', propertyId: 'p'),
      ),
      throwsA(isA<ManagerException>()),
    );
    await expectLater(
      create(
        owner,
        const ManagerDraft(
          fullName: 'An',
          email: 'nam.tran@gmail.com',
          propertyId: 'property-a',
        ),
      ),
      throwsA(isA<ManagerException>()),
    );
  });
}
