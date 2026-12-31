import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/tenant/dashboard/domain/entities/tenant_dashboard.dart';
import 'package:rentflow/features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/bloc/tenant_dashboard_cubit.dart';

class _DashboardRepository implements TenantDashboardRepository {
  _DashboardRepository(this.dashboards, {this.linked = true});

  final List<TenantDashboard> dashboards;
  final bool linked;

  @override
  Future<List<TenantDashboard>> getDashboards(String userDocumentId) async =>
      dashboards;

  @override
  Future<TenantDashboard?> getDashboard(String tenantId) async =>
      dashboards.isEmpty ? null : dashboards.first;

  @override
  Future<bool> hasLinkedProfile(String userDocumentId) async => linked;
}

TenantDashboard _dashboard(String contractId, String owner, String room) =>
    TenantDashboard(
      property: TenantProperty(
        id: '$owner-property',
        name: '$owner property',
        address: '$owner address',
      ),
      room: TenantRoom(id: room, propertyId: '$owner-property', number: room),
      contract: TenantContract(
        id: contractId,
        code: contractId,
        tenantId: '$owner-tenant-profile',
        roomId: room,
        startDate: DateTime(2026),
        endDate: DateTime(2027),
      ),
      invoice: null,
      unreadNotifications: 0,
    );

void main() {
  test('Tenant can select between active contracts across Owners', () async {
    final first = _dashboard('contract-a', 'owner-a', 'room-a');
    final second = _dashboard('contract-b', 'owner-b', 'room-b');
    final cubit = TenantDashboardCubit(_DashboardRepository([first, second]));
    addTearDown(cubit.close);

    await cubit.load('tenant-user-document');
    expect(cubit.state, isA<TenantDashboardLoaded>());
    expect((cubit.state as TenantDashboardLoaded).dashboards, hasLength(2));
    expect(
      (cubit.state as TenantDashboardLoaded).dashboard.contract.id,
      'contract-a',
    );

    cubit.selectContract('contract-b');
    final selected = cubit.state as TenantDashboardLoaded;
    expect(selected.dashboard.contract.id, 'contract-b');
    expect(selected.dashboard.property.id, 'owner-b-property');
    expect(selected.dashboard.room.id, 'room-b');
    expect(selected.dashboards, hasLength(2));
  });

  test(
    'linked Tenant with no active contract gets the history state',
    () async {
      final cubit = TenantDashboardCubit(_DashboardRepository(const []));
      addTearDown(cubit.close);

      await cubit.load('tenant-user-document');
      expect(cubit.state, isA<TenantDashboardLinked>());
    },
  );

  test('unlinked Tenant remains in the invitation-link state', () async {
    final cubit = TenantDashboardCubit(
      _DashboardRepository(const [], linked: false),
    );
    addTearDown(cubit.close);

    await cubit.load('tenant-user-document');
    expect(cubit.state, isA<TenantDashboardUnlinked>());
  });
}
