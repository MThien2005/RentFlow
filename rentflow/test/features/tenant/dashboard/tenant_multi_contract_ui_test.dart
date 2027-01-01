import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/tenant/dashboard/data/repositories/mock_tenant_dashboard_repository.dart';
import 'package:rentflow/features/tenant/dashboard/domain/entities/tenant_dashboard.dart';
import 'package:rentflow/features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import 'package:rentflow/main.dart';
import '../../../support/mock_property_injection.dart';

class _MultiDashboardRepository extends MockTenantDashboardRepository {
  _MultiDashboardRepository({required this.dashboards, required this.linked});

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

TenantDashboard _record({
  required String contractId,
  required String propertyId,
  required String propertyName,
  required String roomId,
  required String roomNumber,
}) => TenantDashboard(
  property: TenantProperty(
    id: propertyId,
    name: propertyName,
    address: '$propertyName, Việt Nam',
  ),
  room: TenantRoom(id: roomId, propertyId: propertyId, number: roomNumber),
  contract: TenantContract(
    id: contractId,
    code: contractId,
    tenantId: '$propertyId-tenant-profile',
    roomId: roomId,
    startDate: DateTime(2026),
    endDate: DateTime(2027),
  ),
  invoice: null,
  unreadNotifications: 0,
);

Future<void> _signInTenant(
  WidgetTester tester,
  TenantDashboardRepository repo,
) async {
  await tester.pumpWidget(
    MyApp(
      authRepository: MockAuthRepository(),
      tenantDashboardRepository: repo,
      propertyRepositoryBuilder: mockPropertyRepository,
      roomRepositoryBuilder: mockRoomRepository,
      restoreSession: false,
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Dùng tài khoản demo'));
  await tester.tap(find.text('Dùng tài khoản demo'));
  await tester.pump();
  await tester.ensureVisible(find.text('Đăng nhập').last);
  await tester.tap(find.text('Đăng nhập').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'linked Tenant without an active contract can link and view history',
    (tester) async {
      await _signInTenant(
        tester,
        _MultiDashboardRepository(dashboards: const [], linked: true),
      );

      expect(
        find.text('Bạn hiện không có hợp đồng thuê đang hiệu lực.'),
        findsOneWidget,
      );
      expect(find.text('Liên kết hợp đồng mới'), findsOneWidget);
      expect(find.text('Xem lịch sử hợp đồng'), findsOneWidget);

      await tester.tap(find.text('Liên kết hợp đồng mới'));
      await tester.pumpAndSettle();
      expect(find.text('Liên kết hợp đồng thuê'), findsOneWidget);
      expect(find.textContaining('cùng Owner hoặc Owner khác'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Tenant dashboard can switch between active Owner contracts', (
    tester,
  ) async {
    await _signInTenant(
      tester,
      _MultiDashboardRepository(
        linked: true,
        dashboards: [
          _record(
            contractId: 'contract-a',
            propertyId: 'property-a',
            propertyName: 'Nhà A',
            roomId: 'room-a',
            roomNumber: 'A1',
          ),
          _record(
            contractId: 'contract-b',
            propertyId: 'property-b',
            propertyName: 'Nhà B',
            roomId: 'room-b',
            roomNumber: 'B2',
          ),
        ],
      ),
    );

    expect(find.text('Phòng A1'), findsOneWidget);
    final selector = find.byKey(
      const ValueKey('tenant-active-contract-selector'),
    );
    expect(selector, findsOneWidget);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà B · Phòng B2').last);
    await tester.pumpAndSettle();

    expect(find.text('Phòng B2'), findsOneWidget);
    expect(find.text('Nhà B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
