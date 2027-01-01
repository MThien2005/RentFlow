import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/maintenance/data/models/owner_repair_request_model.dart';
import 'package:rentflow/features/maintenance/domain/entities/owner_repair_request.dart';
import 'package:rentflow/features/maintenance/domain/repositories/owner_maintenance_repository.dart';
import 'package:rentflow/features/maintenance/domain/usecases/owner_maintenance_usecases.dart';
import 'package:rentflow/features/maintenance/presentation/bloc/owner_maintenance_detail_cubit.dart';
import 'package:rentflow/features/maintenance/presentation/bloc/owner_maintenance_list_cubit.dart';

OwnerRepairRequest _request({
  String id = 'request-001',
  String propertyId = 'property-001',
  String propertyName = 'Nhà A',
  String tenantName = 'Người thuê A',
  RepairStatus status = RepairStatus.open,
}) => OwnerRepairRequest(
  id: id,
  requestCode: id,
  tenantId: 'tenant-business-id',
  tenantName: tenantName,
  roomId: 'room-001',
  roomCode: 'A01',
  propertyId: propertyId,
  propertyName: propertyName,
  issueType: 'water',
  title: 'Rò rỉ nước',
  description: 'Vòi nước bị rò rỉ.',
  status: status,
  createdAt: DateTime.utc(2026, 12, 1),
);

class _MemoryMaintenanceRepository implements OwnerMaintenanceRepository {
  _MemoryMaintenanceRepository(this.requests);

  List<OwnerRepairRequest> requests;
  bool failLoad = false;
  Completer<void>? updateGate;
  int updateCount = 0;

  @override
  Future<OwnerRepairDirectory> getDirectory() async {
    if (failLoad) throw const OwnerRepairException('permission-denied');
    return OwnerRepairDirectory(
      requests: requests,
      properties: {
        for (final request in requests)
          (id: request.propertyId, name: request.propertyName),
      }.toList(),
    );
  }

  @override
  Future<OwnerRepairRequest?> getRequest(String requestId) async {
    if (failLoad) throw const OwnerRepairException('permission-denied');
    for (final request in requests) {
      if (request.id == requestId) return request;
    }
    return null;
  }

  @override
  Future<void> updateStatus(
    String requestId,
    RepairStatus status, {
    String resolutionNote = '',
  }) async {
    updateCount++;
    await updateGate?.future;
    final index = requests.indexWhere((request) => request.id == requestId);
    if (index < 0) throw const OwnerRepairException('not-found');
    final current = requests[index];
    if (!OwnerRepairRequestModel.canTransition(current.status, status)) {
      throw const OwnerRepairException('invalid-transition');
    }
    requests = [
      for (final request in requests)
        if (request.id != requestId)
          request
        else
          _request(
            id: request.id,
            propertyId: request.propertyId,
            propertyName: request.propertyName,
            tenantName: request.tenantName,
            status: status,
          ),
    ];
  }
}

void main() {
  test(
    'list Cubit searches, filters properties and counts from loaded data',
    () async {
      final repository = _MemoryMaintenanceRepository([
        _request(),
        _request(
          id: 'request-002',
          propertyId: 'property-002',
          propertyName: 'Nhà B',
          tenantName: 'Người thuê B',
          status: RepairStatus.completed,
        ),
      ]);
      final cubit = OwnerMaintenanceListCubit(GetOwnerRepairs(repository));
      await cubit.load();

      expect(cubit.state, isA<OwnerMaintenanceListLoaded>());
      var loaded = cubit.state as OwnerMaintenanceListLoaded;
      expect(loaded.visible, hasLength(2));
      expect(loaded.directory.properties, hasLength(2));

      cubit.filterByProperty('property-002');
      cubit.setFilter(OwnerRepairFilter.completed);
      cubit.search('người thuê b');
      loaded = cubit.state as OwnerMaintenanceListLoaded;
      expect(loaded.visible.map((request) => request.id), ['request-002']);

      cubit.search('no-match');
      loaded = cubit.state as OwnerMaintenanceListLoaded;
      expect(loaded.visible, isEmpty);
      await cubit.close();
    },
  );

  test(
    'permission errors remain failure instead of becoming an empty list',
    () async {
      final repository = _MemoryMaintenanceRepository(const [])
        ..failLoad = true;
      final cubit = OwnerMaintenanceListCubit(GetOwnerRepairs(repository));
      await cubit.load();

      expect(cubit.state, isA<OwnerMaintenanceListFailure>());
      await cubit.close();
    },
  );

  test(
    'detail Cubit reloads committed status and ignores duplicate updates',
    () async {
      final repository = _MemoryMaintenanceRepository([_request()])
        ..updateGate = Completer<void>();
      final cubit = OwnerMaintenanceDetailCubit(
        getRepair: GetOwnerRepair(repository),
        updateStatus: UpdateOwnerRepairStatus(repository),
        requestId: 'request-001',
      );
      await cubit.load();

      final first = cubit.changeStatus(
        RepairStatus.inProgress,
        'Đã tiếp nhận yêu cầu.',
      );
      expect((cubit.state as OwnerMaintenanceDetailLoaded).updating, isTrue);
      await cubit.changeStatus(RepairStatus.rejected, 'Đã từ chối yêu cầu.');
      expect(repository.updateCount, 1);

      repository.updateGate!.complete();
      await first;
      final loaded = cubit.state as OwnerMaintenanceDetailLoaded;
      expect(loaded.request.status, RepairStatus.inProgress);
      expect(loaded.updating, isFalse);
      expect(loaded.notice, 'Đã tiếp nhận yêu cầu.');
      await cubit.close();
    },
  );
}
