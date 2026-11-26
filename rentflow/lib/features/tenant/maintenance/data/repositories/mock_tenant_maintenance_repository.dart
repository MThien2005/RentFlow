import '../../../contract/domain/repositories/tenant_contract_repository.dart';
import '../../domain/entities/tenant_maintenance.dart';
import '../../domain/repositories/tenant_maintenance_repository.dart';
import '../models/maintenance_request_model.dart';

/// In-memory stand-in for the `MaintenanceRequests` collection. Rooms come
/// from the Tenant's active contract, so only their own room can be reported.
class MockTenantMaintenanceRepository implements TenantMaintenanceRepository {
  MockTenantMaintenanceRepository(this._contracts);

  final TenantContractRepository _contracts;
  final Map<String, Map<String, Object?>> requests = {};
  final List<TenantMaintenanceRequest> _entities = [];
  final Set<String> _seeded = {};

  @override
  Future<List<TenantMaintenanceRoom>> getRooms(String tenantId) async {
    final contract = await _contracts.getActiveContract(tenantId);
    if (contract == null) return const [];
    return [
      TenantMaintenanceRoom(
        id: contract.roomId,
        code: contract.roomCode,
        propertyName: contract.propertyName,
      ),
    ];
  }

  Future<void> _seed(String tenantId) async {
    if (!_seeded.add(tenantId)) return;
    final rooms = await getRooms(tenantId);
    if (rooms.isEmpty) return;
    final room = rooms.first;
    TenantMaintenanceRequest make(
      int n,
      MaintenanceIssueType type,
      String title,
      String description,
      MaintenanceStatus status,
      DateTime createdAt,
    ) {
      final accepted = status == MaintenanceStatus.pending
          ? null
          : createdAt.add(const Duration(minutes: 30));
      return TenantMaintenanceRequest(
        id: 'tenant-mr-$n',
        code:
            'MR2026${createdAt.month.toString().padLeft(2, '0')}'
            '${createdAt.day.toString().padLeft(2, '0')}${1000 + n}',
        tenantId: tenantId,
        roomId: room.id,
        roomCode: room.code,
        propertyName: room.propertyName,
        issueType: type,
        title: title,
        description: description,
        status: status,
        createdAt: createdAt,
        acknowledgedAt: accepted,
        completedAt: status == MaintenanceStatus.completed
            ? createdAt.add(const Duration(days: 1))
            : null,
      );
    }

    _entities.addAll([
      make(
        1,
        MaintenanceIssueType.water,
        'Rò rỉ vòi nước',
        'Vòi nước trong nhà vệ sinh bị rò rỉ, chảy nước liên tục.',
        MaintenanceStatus.processing,
        DateTime(2026, 11, 17, 14, 30),
      ),
      make(
        2,
        MaintenanceIssueType.electricity,
        'Đèn phòng không sáng',
        'Đèn phòng ngủ không sáng dù đã thay bóng mới.',
        MaintenanceStatus.completed,
        DateTime(2026, 11, 10, 9, 15),
      ),
      make(
        3,
        MaintenanceIssueType.airConditioner,
        'Điều hòa không lạnh',
        'Điều hòa chạy nhưng không ra hơi lạnh.',
        MaintenanceStatus.processing,
        DateTime(2026, 11, 5, 20, 0),
      ),
      make(
        4,
        MaintenanceIssueType.electricity,
        'Ổ cắm bị hỏng',
        'Ổ cắm cạnh giường không có điện.',
        MaintenanceStatus.completed,
        DateTime(2026, 11, 1, 8, 45),
      ),
      make(
        5,
        MaintenanceIssueType.doorLock,
        'Khóa cửa bị kẹt',
        'Khóa cửa chính bị kẹt, khó mở.',
        MaintenanceStatus.rejected,
        DateTime(2026, 10, 28, 18, 20),
      ),
    ]);
  }

  @override
  Future<List<TenantMaintenanceRequest>> getRequests(String tenantId) async {
    await _seed(tenantId);
    return [
      for (final item in _entities)
        if (item.tenantId == tenantId) item,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<String> submit(MaintenanceRequestDraft draft) async {
    await _seed(draft.tenantId);
    final rooms = await getRooms(draft.tenantId);
    final matches = rooms.where((room) => room.id == draft.roomId);
    if (matches.isEmpty) {
      throw const MaintenanceSubmissionException(
        'Bạn không có hợp đồng cho phòng này.',
      );
    }
    final room = matches.first;
    final now = DateTime.now();
    final id = 'MR${now.microsecondsSinceEpoch}';
    final description = draft.description.trim();
    requests[id] = MaintenanceRequestModel.toMap(draft, createdAt: now);
    _entities.add(
      TenantMaintenanceRequest(
        id: id,
        code: id,
        tenantId: draft.tenantId,
        roomId: room.id,
        roomCode: room.code,
        propertyName: room.propertyName,
        issueType: draft.issueType,
        title: description.length > 40
            ? '${description.substring(0, 40)}…'
            : description,
        description: description,
        status: MaintenanceStatus.pending,
        createdAt: now,
        imagePaths: List.of(draft.imagePaths),
      ),
    );
    return id;
  }
}
