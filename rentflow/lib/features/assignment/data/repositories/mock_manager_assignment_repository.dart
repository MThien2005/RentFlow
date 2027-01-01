import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/manager_assignment.dart';
import '../../domain/repositories/manager_assignment_repository.dart';

/// In-memory stand-in until Firebase is connected. It stores assignments only;
/// it never creates a Firebase Authentication account, so new managers stay
/// `pending` until the real account flow exists.
class MockManagerAssignmentRepository implements ManagerAssignmentRepository {
  MockManagerAssignmentRepository({required RoomRepository roomRepository})
    : _roomRepository = roomRepository;

  final RoomRepository _roomRepository;
  List<ManagerAssignment>? _managers;
  var _sequence = 0;

  Future<List<ManagerAssignment>> _load(String ownerId) async {
    final existing = _managers;
    if (existing != null) return existing;
    final inventory = await _roomRepository.getInventory();
    final ids = [for (final p in inventory.properties) p.id];
    String at(int i) => ids.isEmpty ? '' : ids[i % ids.length];
    ManagerAssignment seed(
      int n,
      String name,
      String email,
      String phone,
      int property,
      Set<ManagerPermission> permissions,
      ManagerStatus status,
    ) => ManagerAssignment(
      id: 'manager-$n',
      ownerId: ownerId,
      fullName: name,
      email: email,
      phone: phone,
      propertyId: at(property),
      permissions: permissions,
      status: status,
      createdAt: DateTime(2025, 6 + n, 5),
    );
    _sequence = 3;
    return _managers = [
      seed(
        1,
        'Trần Văn Nam',
        'nam.tran@gmail.com',
        '0932456789',
        0,
        {...ManagerPermission.values}..remove(ManagerPermission.revenue),
        ManagerStatus.active,
      ),
      seed(2, 'Lê Thị Mai', 'mai.le@gmail.com', '0912345678', 1, {
        ManagerPermission.rooms,
        ManagerPermission.tenants,
      }, ManagerStatus.active),
      seed(
        3,
        'Phạm Quốc Huy',
        'huy.pham@gmail.com',
        '0987654321',
        2,
        {ManagerPermission.maintenance},
        ManagerStatus.suspended,
      ),
    ];
  }

  @override
  Future<ManagerDirectory> getDirectory(String ownerId) async {
    final managers = await _load(ownerId);
    final inventory = await _roomRepository.getInventory();
    return ManagerDirectory(
      managers: [
        for (final m in managers)
          if (m.ownerId == ownerId) m,
      ],
      properties: [
        for (final p in inventory.properties)
          ManagerProperty(id: p.id, name: p.name),
      ],
    );
  }

  @override
  Future<ManagerAssignment?> getManager(String managerId) async {
    final managers = _managers ?? await _load('demo-owner');
    for (final m in managers) {
      if (m.id == managerId) return m;
    }
    return null;
  }

  @override
  Stream<ManagerAssignment?> watchManager(String managerId) async* {
    yield await getManager(managerId);
  }

  @override
  Future<ManagerAssignment> create(String ownerId, ManagerDraft draft) async {
    final managers = await _load(ownerId);
    final email = draft.email.trim().toLowerCase();
    if (managers.any((m) => m.email.toLowerCase() == email)) {
      throw const ManagerException(
        'Email này đã được dùng cho một quản lý viên.',
      );
    }
    final manager = ManagerAssignment(
      id: 'manager-${++_sequence}',
      ownerId: ownerId,
      fullName: draft.fullName.trim(),
      email: draft.email.trim(),
      phone: draft.phone.trim(),
      propertyId: draft.propertyId!,
      propertyIds: draft.propertyIds.isEmpty
          ? {draft.propertyId!}
          : Set.of(draft.propertyIds),
      permissions: Set.of(draft.permissions),
      status: ManagerStatus.pending,
      createdAt: DateTime.now(),
    );
    managers.add(manager);
    return manager;
  }

  @override
  Future<ManagerAssignment> update(ManagerAssignment manager) async {
    final managers = await _load(manager.ownerId);
    final index = managers.indexWhere((m) => m.id == manager.id);
    if (index < 0) throw const ManagerException('Không tìm thấy quản lý viên.');
    final email = manager.email.toLowerCase();
    if (managers.any(
      (m) => m.id != manager.id && m.email.toLowerCase() == email,
    )) {
      throw const ManagerException(
        'Email này đã được dùng cho một quản lý viên.',
      );
    }
    managers[index] = manager;
    return manager;
  }

  @override
  Future<ManagerAssignment> updateOwnProfile({
    required String managerId,
    required String fullName,
    required String phone,
  }) async {
    final managers = _managers ?? await _load('demo-owner');
    final index = managers.indexWhere((manager) => manager.id == managerId);
    if (index < 0 || managers[index].status != ManagerStatus.active) {
      throw const ManagerException('Không tìm thấy tài khoản đang hoạt động.');
    }
    final updated = managers[index].copyWith(
      fullName: fullName.trim(),
      phone: phone.trim(),
    );
    managers[index] = updated;
    return updated;
  }
}
