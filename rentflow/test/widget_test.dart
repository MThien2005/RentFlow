import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/auth/presentation/widgets/rentflow_logo.dart';
import 'package:rentflow/features/property/presentation/widgets/property_editor_dialog.dart';
import 'package:rentflow/main.dart';

void main() {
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

    await tester.pumpWidget(const MyApp());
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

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

    expect(find.text('Đang hoàn thiện'), findsOneWidget);
    expect(find.text('Truy cập nhanh'), findsOneWidget);
  });

  testWidgets(
    'owner dashboard opens the service feature from bottom navigation',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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
    expect(find.text('Chưa có lịch sử thay đổi'), findsOneWidget);
  });

  testWidgets('home navigation returns from property and room screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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
    expect(find.text('Tầng'), findsNothing);
    expect(find.text('Loại phòng'), findsNothing);
  });

  testWidgets('OW11 to OW12 and OW13 navigation works', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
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
  });
}
