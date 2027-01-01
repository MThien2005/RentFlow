import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/manager/dashboard/presentation/pages/manager_dashboard_page.dart';
import 'package:rentflow/features/maintenance/data/repositories/mock_owner_maintenance_repository.dart';
import 'package:rentflow/main.dart';
import '../../support/mock_property_injection.dart';

Future<void> _loginAsManager(
  WidgetTester tester, {
  bool light = false,
  Size size = const Size(390, 900),
  double topPadding = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: topPadding);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  await tester.pumpWidget(
    MyApp(
      authRepository: MockAuthRepository(),
      propertyRepositoryBuilder: mockPropertyRepository,
      roomRepositoryBuilder: mockRoomRepository,
      ownerMaintenanceRepositoryBuilder: (context) =>
          MockOwnerMaintenanceRepository(
            roomRepository: mockRoomRepository(context),
          ),
      restoreSession: false,
    ),
  );
  await tester.pumpAndSettle();
  if (light) {
    await tester.tap(find.byTooltip('Chuyển sang giao diện sáng'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Chủ nhà / Quản lý'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Dùng tài khoản quản lý viên'));
  await tester.tap(find.text('Dùng tài khoản quản lý viên'));
  await tester.pump();
  await tester.tap(find.text('Đăng nhập').last);
  await tester.pumpAndSettle();
}

void main() {
  for (final light in [false, true]) {
    testWidgets(
      'manager dashboard fits a compact ${light ? "light" : "dark"} screen',
      (tester) async {
        await _loginAsManager(
          tester,
          light: light,
          size: const Size(320, 640),
          topPadding: 32,
        );
        expect(find.byType(ManagerDashboardPage), findsOneWidget);
        final headerImage = find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/tenant_building_${light ? "day" : "night"}.png',
        );
        expect(headerImage, findsOneWidget);
        final imageBounds = tester.getRect(headerImage);
        final headerBounds = tester.getRect(
          find.byKey(const ValueKey('manager-dashboard-header')),
        );
        expect(headerBounds.left, 0);
        expect(headerBounds.top, 0);
        expect(headerBounds.width, 320);
        expect(imageBounds.right, headerBounds.right);
        expect(imageBounds.bottom, headerBounds.bottom);
        expect(imageBounds.width, closeTo(320 * .62, .01));
        expect(tester.getTopLeft(find.text('Xin chào,')).dy, greaterThan(32));
        expect(find.text('Người thuê'), findsOneWidget);
        await tester.tap(find.text('Người thuê'));
        await tester.pumpAndSettle();
        expect(find.text('Tìm theo tên, số điện thoại'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('manager signs in to own dashboard with granted shortcuts only', (
    tester,
  ) async {
    await _loginAsManager(tester);
    expect(find.text('Trần Văn Nam'), findsOneWidget);
    expect(find.text('Quản lý viên'), findsWidgets);
    for (final label in ['Phòng', 'Người thuê', 'Hợp đồng', 'Hóa đơn']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Đã thu (hóa đơn đã thanh toán)'), findsNothing);
    expect(find.text('Quản lý nhà trọ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manager opens rooms, renters and bills from the dashboard', (
    tester,
  ) async {
    await _loginAsManager(tester);
    final navigator = Navigator.of(tester.element(find.byType(Scaffold).first));

    navigator.pushNamed('/manager/rooms');
    await tester.pumpAndSettle();
    expect(find.text('Tất cả (', skipOffstage: false), findsNothing);
    expect(find.textContaining('Tất cả ('), findsOneWidget);
    expect(tester.takeException(), isNull);

    navigator.pushNamed('/manager/renters');
    await tester.pumpAndSettle();
    expect(find.text('Người thuê'), findsWidgets);
    expect(tester.takeException(), isNull);

    navigator.pushNamed('/manager/bills');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
