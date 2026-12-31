import '../../../contract/domain/repositories/tenant_contract_repository.dart';
import 'dart:async';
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
  final Map<String, StreamController<List<TenantMaintenanceRequest>>> _updates =
      {};
  int _sessionGeneration = 0;

  void resetSession() {
    _sessionGeneration++;
    requests.clear();
    _entities.clear();
    _seeded.clear();
    for (final controller in _updates.values) {
      unawaited(controller.close());
    }
    _updates.clear();
  }

  void _checkSession(int generation) {
    if (generation != _sessionGeneration) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
  }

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
    final generation = _sessionGeneration;
    if (!_seeded.add(tenantId)) return;
    final rooms = await getRooms(tenantId);
    _checkSession(generation);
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
  Stream<List<TenantMaintenanceRequest>> watchRequests(String tenantId) async* {
    await _seed(tenantId);
    final updates = _updates.putIfAbsent(
      tenantId,
      () => StreamController<List<TenantMaintenanceRequest>>.broadcast(),
    );
    yield await getRequests(tenantId);
    yield* updates.stream;
  }

  @override
  Stream<TenantMaintenanceRequest?> watchRequest(
    String tenantId,
    String requestId,
  ) => watchRequests(tenantId).map((requests) {
    for (final request in requests) {
      if (request.id == requestId) return request;
    }
    return null;
  });

  @override
  Future<String> submit(MaintenanceRequestDraft draft) async {
    final generation = _sessionGeneration;
    await _seed(draft.tenantId);
    final rooms = await getRooms(draft.tenantId);
    _checkSession(generation);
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
    _updates[draft.tenantId]?.add(await getRequests(draft.tenantId));
    return id;
  }

  @override
  Future<void> cancelPending(String requestId) async {
    final index = _entities.indexWhere((request) => request.id == requestId);
    if (index < 0) throw const MaintenanceSubmissionException('Không tìm thấy yêu cầu.');
    final request = _entities[index];
    if (!request.canCancel) {
      throw const MaintenanceSubmissionException('Chỉ yêu cầu đang chờ tiếp nhận mới có thể hủy.');
    }
    _entities[index] = TenantMaintenanceRequest(
      id: request.id, code: request.code, tenantId: request.tenantId,
      roomId: request.roomId, roomCode: request.roomCode,
      propertyName: request.propertyName, issueType: request.issueType,
      title: request.title, description: request.description,
      status: MaintenanceStatus.cancelled, createdAt: request.createdAt,
      acknowledgedAt: DateTime.now(), completedAt: request.completedAt,
      imagePaths: request.imagePaths, resolutionNote: request.resolutionNote,
    );
  }
}
