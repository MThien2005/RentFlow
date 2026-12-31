import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/bill/data/repositories/mock_owner_bill_repository.dart';
import 'package:rentflow/features/dashboard_owner/presentation/widgets/owner_list_widgets.dart';
import 'package:rentflow/features/dashboard_owner/data/repositories/mock_owner_dashboard_repository.dart';
import 'package:rentflow/features/auth/presentation/widgets/rentflow_logo.dart';
import 'package:rentflow/features/maintenance/data/repositories/mock_owner_maintenance_repository.dart';
import 'package:rentflow/features/property/presentation/widgets/property_editor_dialog.dart';
import 'package:rentflow/features/service/data/repositories/mock_service_repository.dart';
import 'package:rentflow/features/tenant/account/data/repositories/mock_tenant_account_repository.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/mock_tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/contract/data/repositories/mock_tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/dashboard/data/repositories/mock_tenant_dashboard_repository.dart';
import 'package:rentflow/features/tenant/maintenance/data/repositories/mock_tenant_maintenance_repository.dart';
import 'package:rentflow/main.dart';
import 'support/mock_property_injection.dart';

void main() {
  testWidgets('owner renter list has no direct add action', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byType(Scaffold).first),
    ).pushNamed('/owner/tenants');
    await tester.pumpAndSettle();

    expect(find.text('Quản lý người thuê'), findsOneWidget);
    expect(find.text('Tất cả (22)'), findsOneWidget);
    expect(find.byTooltip('Thêm người thuê'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Thêm người thuê'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'owner renter management lists, filters, opens detail and forms',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MyApp(
          authRepository: MockAuthRepository(),
          propertyRepositoryBuilder: mockPropertyRepository,
          roomRepositoryBuilder: mockRoomRepository,
          restoreSession: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chủ nhà / Quản lý'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Dùng tài khoản demo'));
      await tester.tap(find.text('Dùng tài khoản demo'));
      await tester.pump();
      await tester.tap(find.text('Đăng nhập').last);
      await tester.pumpAndSettle();
      Navigator.of(
        tester.element(find.byType(Scaffold).first),
      ).pushNamed('/owner/tenants');
      await tester.pumpAndSettle();

      expect(find.text('Quản lý người thuê'), findsOneWidget);
      expect(find.text('Tất cả (22)'), findsOneWidget);
      expect(find.text('Đã rời đi (2)'), findsOneWidget);
      await tester.ensureVisible(find.text('Đã rời đi (2)'));
      await tester.tap(find.text('Đã rời đi (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Đỗ Đức Anh'), findsOneWidget);
      expect(find.text('Nguyễn Văn An'), findsNothing);
      await tester.ensureVisible(find.text('Tất cả (22)'));
      await tester.tap(find.text('Tất cả (22)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'văn an');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nguyễn Văn An'));
      await tester.pumpAndSettle();

      expect(find.text('Chi tiết người thuê'), findsOneWidget);
      expect(find.text('Thông tin cá nhân'), findsOneWidget);
      expect(find.text('Nhắn tin'), findsOneWidget);
      await tester.tap(find.text('Hợp đồng'));
      await tester.pumpAndSettle();
      expect(find.text('Gia hạn hợp đồng'), findsOneWidget);
      expect(find.text('Nhắn tin'), findsNothing);
      await tester.tap(find.text('Thanh toán'));
      await tester.pumpAndSettle();
      expect(find.text('Đã thanh toán'), findsWidgets);
      await tester.tap(find.text('Lịch sử'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ký hợp đồng'), findsOneWidget);

      await tester.tap(find.byTooltip('Chỉnh sửa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '');
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập họ và tên.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).first,
        'Nguyễn Văn Bảo',
      );
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pumpAndSettle();
      expect(find.text('Nguyễn Văn Bảo'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tenant account opens profile edit and settings and signs out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RentFlowApp(
        authRepository: MockAuthRepository(),
        tenantAccountRepository: MockTenantAccountRepository(),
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
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Cá nhân'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.text('Người thuê'), findsOneWidget);
    await tester.tap(find.text('Thông tin cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Chỉnh sửa thông tin'), findsOneWidget);
    expect(find.text('Khác'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.enterText(find.byType(TextField).at(1), '123');
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập họ và tên.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Nguyễn Văn B');
    await tester.enterText(find.byType(TextField).at(1), '0987654321');
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn B'), findsOneWidget);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('Phiên bản ứng dụng'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập'), findsWidgets);
    expect(await tester.binding.handlePopRoute(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Chỉnh sửa thông tin'), findsNothing);
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.ensureVisible(find.text('Đăng nhập').last);
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Cá nhân'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.text('Nguyễn Văn B'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tenant maintenance form validates, limits images and submits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        tenantContractRepository: MockTenantContractRepository(),
        tenantMaintenanceRepository: MockTenantMaintenanceRepository(
          MockTenantContractRepository(),
        ),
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
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Yêu cầu'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tất cả (5)'), findsOneWidget);
    expect(find.text('Đang xử lý (2)'), findsOneWidget);
    await tester.tap(find.text('Rò rỉ vòi nước'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
    expect(find.text('Tiến độ xử lý'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo yêu cầu mới'));
    await tester.pumpAndSettle();
    expect(find.text('Gửi yêu cầu'), findsOneWidget);
    expect(find.text('0/500'), findsOneWidget);
    await tester.tap(find.text('Gửi yêu cầu'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập mô tả sự cố.'), findsOneWidget);
    await tester.tap(find.text('Điện'));
    await tester.enterText(find.byType(TextField), 'Mất điện ổ cắm');
    await tester.pump();
    expect(find.text('14/500'), findsOneWidget);
    await tester.tap(find.text('Gửi yêu cầu'));
    await tester.pumpAndSettle();
    expect(find.text('Đã gửi yêu cầu sửa chữa thành công.'), findsOneWidget);
    expect(find.text('Tất cả (6)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tenant bills list filters and opens invoice detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        tenantBillRepository: MockTenantBillRepository(),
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
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Hóa đơn'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quản lý hóa đơn'), findsOneWidget);
    expect(find.textContaining('Theo dõi và thanh toán'), findsNothing);
    expect(find.text('Tất cả (6)'), findsOneWidget);
    expect(find.text('Đã thanh toán (4)'), findsOneWidget);
    await tester.tap(find.text('Chưa thanh toán (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Hóa đơn tháng 11/2026'), findsOneWidget);
    expect(find.text('Hóa đơn tháng 10/2026'), findsNothing);
    await tester.tap(find.text('Hóa đơn tháng 11/2026'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    expect(find.text('Thanh toán online'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tenant dashboard fits a compact dark screen and explains placeholders',
    (tester) async {
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MyApp(
          authRepository: MockAuthRepository(),
          tenantContractRepository: MockTenantContractRepository(),
          tenantDashboardRepository: MockTenantDashboardRepository(),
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
      expect(find.text('Phòng A302'), findsOneWidget);
      expect(find.text('Nhà trọ An Phúc'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Xem chi tiết'));
      expect(find.text('#HD0018'), findsOneWidget);
      await tester.tap(find.text('Xem chi tiết'));
      await tester.pumpAndSettle();
      expect(find.text('Hợp đồng thuê'), findsNothing);
      expect(find.text('Hợp đồng #HD0018'), findsOneWidget);
      expect(find.text('Đang hiệu lực'), findsOneWidget);
      expect(find.text('Đã hết hạn'), findsNothing);
      await Scrollable.ensureVisible(
        tester.element(find.text('Xem chi tiết').first),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết').first);
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết hợp đồng'), findsOneWidget);
      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      expect(find.text('Chưa chuyển đi'), findsOneWidget);
      expect(find.text('Hợp đồng dữ liệu mẫu của RentFlow'), findsOneWidget);
      await tester.dragUntilVisible(
        find.text('Người tạo hợp đồng'),
        find.byType(SingleChildScrollView),
        const Offset(0, -100),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('Tải hợp đồng').first),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tải hợp đồng').first);
      await tester.pump();
      expect(find.text('Tải hợp đồng đang được xây dựng.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Phòng đang thuê'), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tenant demo follows the selected role and cannot open Owner routes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MyApp(
          authRepository: MockAuthRepository(),
          tenantDashboardRepository: MockTenantDashboardRepository(),
          propertyRepositoryBuilder: mockPropertyRepository,
          roomRepositoryBuilder: mockRoomRepository,
          restoreSession: false,
        ),
      );
      await tester.pumpAndSettle();

      Semantics role(String label) => tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == label,
        ),
      );

      const tenant = 'Người thuê (Tenant)';
      const owner = 'Chủ nhà / Quản lý (Owner / Manager)';
      expect(role(tenant).properties.selected, isTrue);
      expect(role(owner).properties.selected, isFalse);

      await tester.tap(find.text('Chủ nhà / Quản lý'));
      await tester.pumpAndSettle();
      expect(role(tenant).properties.selected, isFalse);
      expect(role(owner).properties.selected, isTrue);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Chuyển sang giao diện sáng'));
      await tester.pumpAndSettle();
      expect(role(owner).properties.selected, isTrue);
      await tester.tap(find.text('Người thuê'));
      await tester.pumpAndSettle();
      expect(role(tenant).properties.selected, isTrue);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(430, 932);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Dùng tài khoản demo'));
      expect(find.text('tenant123 / tenant123'), findsOneWidget);
      await tester.tap(find.text('Dùng tài khoản demo'));
      await tester.pump();
      await tester.ensureVisible(find.text('Đăng nhập').last);
      await tester.tap(find.text('Đăng nhập').last);
      await tester.pumpAndSettle();
      expect(find.text('Phòng A302'), findsOneWidget);
      tester.view.physicalSize = const Size(320, 780);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(430, 932);
      await tester.pumpAndSettle();
      final context = tester.element(find.text('Phòng A302'));
      Navigator.of(context).pushNamed(AppRoutes.ownerDashboard);
      await tester.pumpAndSettle();
      expect(find.text('Chủ sở hữu!'), findsNothing);
      expect(find.text('Chào mừng!'), findsOneWidget);
      Navigator.of(tester.element(find.text('Chào mừng!'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      expect(find.text('Chào mừng!'), findsOneWidget);
    },
  );

  testWidgets(
    'property editor has a premium compact header and floor control',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => FilledButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const PropertyEditorDialog(),
                  ),
                  child: const Text('Mở biểu mẫu'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở biểu mẫu'));
      await tester.pumpAndSettle();

      expect(find.text('Thêm nhà trọ'), findsNWidgets(2));
      expect(
        find.text('Nhập thông tin nhà trọ mới vào hệ thống'),
        findsNothing,
      );
      expect(find.text('Nhập tên nhà trọ'), findsOneWidget);
      expect(find.text('Nhập địa chỉ chi tiết'), findsOneWidget);
      expect(find.byTooltip('Đóng'), findsOneWidget);
      await tester.tap(find.byTooltip('Tăng số tầng'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .controller
            ?.text,
        '2',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('login theme choice applies to owner destinations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        ownerDashboardRepository: MockOwnerDashboardRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.dark.colorScheme.surface,
    );
    await tester.tap(find.byTooltip('Chuyển sang giao diện sáng'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.colorScheme.surface,
    );
    final welcomeHeading = tester.widget<Text>(find.text('Chào mừng!'));
    expect(welcomeHeading.style?.color, const Color(0xFF0F172A));
    expect(welcomeHeading.style?.shadows, isNull);
    final loginLogoFinder = find.byType(RentFlowLogo).first;
    expect(
      find.descendant(
        of: loginLogoFinder,
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
    );
    final wordmark = tester.widget<Text>(
      find.descendant(of: loginLogoFinder, matching: find.byType(Text)),
    );
    final wordmarkSpans = (wordmark.textSpan as TextSpan).children!;
    expect(
      (wordmarkSpans[0] as TextSpan).style?.color,
      RentFlowPalette.lightText,
    );
    expect((wordmarkSpans[1] as TextSpan).style?.color, RentFlowPalette.accent);

    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    expect(
      tester.widget<Text>(find.text('Xin chào,')).style?.color,
      RentFlowPalette.deepBlueOnLightImage,
    );
    expect(
      tester.widget<Text>(find.text('Xin chào,')).style?.fontWeight,
      FontWeight.w700,
    );
    expect(
      tester.widget<Text>(find.text('Chủ sở hữu!')).style?.color,
      RentFlowPalette.accent,
    );
    expect(
      tester.widget<Text>(find.text('Chủ sở hữu!')).style?.fontWeight,
      FontWeight.w800,
    );
    expect(
      tester
          .widget<Text>(
            find.text('Quản lý nhà trọ của bạn dễ dàng và hiệu quả hơn.'),
          )
          .style
          ?.color,
      RentFlowPalette.deepBlueOnLightImage,
    );
    expect(
      tester
          .widget<Text>(
            find.text('Quản lý nhà trọ của bạn dễ dàng và hiệu quả hơn.'),
          )
          .style
          ?.fontWeight,
      FontWeight.w600,
    );
    final logo = tester.widget<RentFlowLogo>(find.byType(RentFlowLogo));
    expect(logo.size, 72);
    expect(logo.lightOnDark, isFalse);

    await tester.tap(find.text('Nhà trọ').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    await tester.ensureVisible(find.text('Nhà trọ Nhà A'));
    await tester.tap(find.text('Nhà trọ Nhà A').first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    await tester.tap(find.text('Phòng').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('A101'));
    await tester.tap(find.text('A101').first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );

    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
  });

  testWidgets('demo sign-in opens the owner dashboard and its routes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        ownerDashboardRepository: MockOwnerDashboardRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();

    expect(find.text('Chủ sở hữu!'), findsOneWidget);
    expect(find.text('Số liệu minh họa cho tài khoản demo'), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    final moreAction = find.text('Chức năng khác');
    await tester.ensureVisible(moreAction);
    await tester.tap(moreAction);
    await tester.pumpAndSettle();

    expect(find.text('Đang hoàn thiện'), findsNothing);
    expect(
      find.text(
        'Đây là màn hình chờ để nối nghiệp vụ trong bước phát triển tiếp theo.',
      ),
      findsNothing,
    );
    expect(find.text('Quản lý vận hành'), findsOneWidget);
    expect(find.text('Thống kê & báo cáo'), findsOneWidget);
    expect(find.text('Quản lý nhân sự'), findsOneWidget);
    expect(find.text('Hóa đơn'), findsOneWidget);
    expect(find.text('Yêu cầu sửa chữa'), findsOneWidget);
    expect(find.text('Nhân viên'), findsOneWidget);
  });

  testWidgets(
    'owner dashboard opens the service feature from bottom navigation',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MyApp(
          authRepository: MockAuthRepository(),
          propertyRepositoryBuilder: mockPropertyRepository,
          roomRepositoryBuilder: mockRoomRepository,
          serviceRepositoryBuilder: (context) => MockServiceRepository(
            roomRepository: mockRoomRepository(context),
          ),
          restoreSession: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chủ nhà / Quản lý'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Dùng tài khoản demo'));
      await tester.tap(find.text('Dùng tài khoản demo'));
      await tester.pump();
      await tester.tap(find.text('Đăng nhập').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dịch vụ').last);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.text('Dịch vụ'),
        ),
        findsOneWidget,
      );
      expect(find.text('Tất cả (4)'), findsOneWidget);

      await tester.tap(find.text('Đang áp dụng (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Điện'), findsOneWidget);
      expect(find.text('Vệ sinh'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rooms navigation opens linked A101 details and room tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        ownerDashboardRepository: MockOwnerDashboardRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    expect(find.text('Quản lý phòng trọ'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    final lastRoom = find.text('C204');
    await tester.ensureVisible(lastRoom);
    expect(lastRoom, findsOneWidget);

    final firstRoom = find.text('A101');
    await tester.ensureVisible(firstRoom);
    await tester.tap(firstRoom);
    await tester.pumpAndSettle();
    expect(find.text('Phòng A101'), findsOneWidget);
    expect(find.text('Thông tin'), findsOneWidget);
    expect(find.text('Lịch sử'), findsOneWidget);
    expect(find.text('Cập nhật trạng thái'), findsOneWidget);
    expect(find.text('Chỉnh sửa'), findsWidgets);
    await tester.ensureVisible(find.text('Lịch sử'));
    await tester.tap(find.text('Lịch sử'));
    await tester.pumpAndSettle();
    expect(find.text('Kỳ trước'), findsOneWidget);
    expect(find.text('Kỳ hiện tại'), findsOneWidget);
  });

  testWidgets('home navigation returns from property and room screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        ownerDashboardRepository: MockOwnerDashboardRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nhà trọ').last);
    await tester.pumpAndSettle();
    expect(find.text('Quản lý nhà trọ'), findsOneWidget);
    await tester.tap(find.text('Trang chủ').last);
    await tester.pumpAndSettle();
    expect(find.text('Chủ sở hữu!'), findsOneWidget);

    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    expect(find.text('Quản lý phòng trọ'), findsOneWidget);
    await tester.tap(find.text('Trang chủ').last);
    await tester.pumpAndSettle();
    expect(find.text('Chủ sở hữu!'), findsOneWidget);
  });

  testWidgets('property detail shows only linked rooms and invoices', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà trọ').last);
    await tester.pumpAndSettle();

    expect(find.text('Danh sách nhà trọ (3)'), findsOneWidget);
    await tester.ensureVisible(find.text('Nhà trọ Nhà A'));
    await tester.tap(find.text('Nhà trọ Nhà A').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Phòng').first);
    await tester.pumpAndSettle();
    expect(find.text('A101'), findsOneWidget);
    expect(find.text('A102'), findsOneWidget);
    expect(find.text('B101'), findsNothing);
  });

  testWidgets('property quick action opens its filtered room management', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà trọ').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Nhà trọ Nhà A'));
    await tester.tap(find.text('Nhà trọ Nhà A').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quản lý phòng'));
    await tester.pumpAndSettle();

    expect(find.text('Danh sách phòng (10)'), findsOneWidget);
    expect(find.text('A101'), findsOneWidget);
    expect(find.text('B101'), findsNothing);

    await tester.tap(find.text('Thêm phòng'));
    await tester.pumpAndSettle();
    final propertyDropdown = tester.widget<DropdownButtonFormField<String>>(
      find.byType(DropdownButtonFormField<String>).first,
    );
    expect(propertyDropdown.initialValue, 'property-a');
    await tester.ensureVisible(find.text('Hủy'));
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('A101'));
    await tester.tap(find.text('A101'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    expect(find.text('HD-A101-001'), findsOneWidget);
  });

  testWidgets('property screens fit a compact phone viewport', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà trọ').last);
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(320, 780);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Nhà trọ Nhà A'));
    await tester.tap(find.text('Nhà trọ Nhà A').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Phòng').first);
    await tester.pumpAndSettle();
    expect(find.text('A101'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OW10 add room page shows confirmed fields only', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm phòng'));
    await tester.pumpAndSettle();

    expect(find.text('Thêm phòng trọ'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Mã phòng'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Diện tích'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'Giá thuê cơ bản'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextFormField, 'Ghi chú'), findsOneWidget);
    expect(find.text('Tầng'), findsOneWidget);
    expect(find.text('Loại phòng'), findsNothing);
  });

  testWidgets('OW11 to OW12 and OW13 navigation works', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('A101'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chỉnh sửa').first);
    await tester.pumpAndSettle();
    expect(find.text('Chỉnh sửa phòng'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cập nhật trạng thái'));
    await tester.pumpAndSettle();
    expect(find.text('Cập nhật trạng thái'), findsWidgets);
    expect(find.text('OCCUPIED – Đang thuê'), findsOneWidget);
    expect(find.text('AVAILABLE – Trống'), findsOneWidget);
    expect(find.text('MAINTENANCE – Bảo trì'), findsOneWidget);
    await tester.ensureVisible(find.text('MAINTENANCE – Bảo trì'));
    await tester.tap(find.text('MAINTENANCE – Bảo trì'));
    await tester.ensureVisible(find.text('Cập nhật'));
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    expect(find.text('Bảo trì'), findsWidgets);
  });

  testWidgets('owner contracts, bills, maintenance and revenue screens work', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RentFlowApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        contractRepositoryBuilder: mockContractRepository,
        ownerBillRepositoryBuilder: (context) => MockOwnerBillRepository(
          roomRepository: mockRoomRepository(context),
        ),
        ownerMaintenanceRepositoryBuilder: (context) =>
            MockOwnerMaintenanceRepository(
              roomRepository: mockRoomRepository(context),
            ),
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    final navigator = Navigator.of(tester.element(find.byType(Scaffold).first));

    navigator.pushNamed('/owner/revenue');
    await tester.pumpAndSettle();
    expect(find.text('Quản lý doanh thu'), findsOneWidget);
    expect(
      find.text('Chỉ hóa đơn đã thanh toán được tính là doanh thu thực thu.'),
      findsOneWidget,
    );
    final yearFilter = find.widgetWithText(ChoiceChip, 'Năm nay');
    await tester.ensureVisible(yearFilter);
    await tester.tap(yearFilter);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    navigator.pop();
    await tester.pumpAndSettle();

    navigator.pushNamed('/owner/bills');
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(ChoiceChip, 'Đã thanh toán'),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Đã thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(OwnerListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    expect(find.text('Chi tiết thanh toán'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();

    navigator.pushNamed('/owner/contracts');
    await tester.pumpAndSettle();
    expect(find.text('Đang hiệu lực'), findsWidgets);
    navigator.pop();
    await tester.pumpAndSettle();

    navigator.pushNamed('/owner/maintenance');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Đã từ chối'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Đã từ chối'));
    await tester.pumpAndSettle();
    expect(find.textContaining('B204'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner manager list opens detail and the add wizard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MyApp(
        authRepository: MockAuthRepository(),
        propertyRepositoryBuilder: mockPropertyRepository,
        roomRepositoryBuilder: mockRoomRepository,
        restoreSession: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dùng tài khoản demo'));
    await tester.tap(find.text('Dùng tài khoản demo'));
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    final navigator = Navigator.of(tester.element(find.byType(Scaffold).first));

    navigator.pushNamed('/owner/managers');
    await tester.pumpAndSettle();
    expect(find.text('Trần Văn Nam'), findsOneWidget);
    await tester.tap(find.text('Trần Văn Nam'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
    expect(find.text('Quản lý phòng'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Thêm quản lý viên'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Email không hợp lệ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
