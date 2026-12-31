import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/app/theme/app_theme_cubit.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/dashboard_owner/data/repositories/mock_owner_dashboard_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/repositories/auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/pages/login_page.dart';
import 'package:rentflow/main.dart';
import '../../support/mock_property_injection.dart';

void main() {
  test('demo credentials must match the selected role', () async {
    final repository = MockAuthRepository();
    await expectLater(
      repository.signIn(
        username: 'admin123',
        password: 'admin123',
        role: UserRole.tenant,
      ),
      throwsA(isA<AuthFailure>()),
    );
    expect(repository.currentUser, isNull);
    await expectLater(
      repository.signIn(
        username: 'tenant123',
        password: 'tenant123',
        role: UserRole.owner,
      ),
      throwsA(isA<AuthFailure>()),
    );
    expect(repository.currentUser, isNull);
  });

  testWidgets('login exposes unavailable paths and theme-aware labels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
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

    expect(find.text('Ghi nhớ đăng nhập'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('Quên mật khẩu?'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('Chưa khả dụng'),
      ),
      findsOneWidget,
    );
    expect(find.text('Email hoặc số điện thoại'), findsOneWidget);
    expect(find.text('Mật khẩu'), findsOneWidget);
    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(
      _heroImage('assets/images/tenant_building_night.png'),
      findsOneWidget,
    );
    final darkImage = tester.getRect(
      _heroImage('assets/images/tenant_building_night.png'),
    );
    expect(darkImage.left, closeTo(390 * .20, .01));
    expect(darkImage.width, 390);
    expect(
      tester
          .widget<Image>(_heroImage('assets/images/tenant_building_night.png'))
          .fit,
      BoxFit.fitHeight,
    );
    expect(
      find.text('Dùng tài khoản demo'),
      kDebugMode ? findsOneWidget : findsNothing,
    );

    await tester.tap(find.byTooltip('Chuyển sang giao diện sáng'));
    await tester.pumpAndSettle();

    final welcome = tester.widget<Text>(find.text('Chào mừng!'));
    expect(welcome.style?.color, const Color(0xFF0F172A));
    expect(welcome.style?.shadows, isNull);
    expect(_heroImage('assets/images/tenant_building_day.png'), findsOneWidget);
    final lightImage = tester.getRect(
      _heroImage('assets/images/tenant_building_day.png'),
    );
    expect(lightImage.left, closeTo(390 * .20, .01));
    expect(lightImage.width, 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small iOS screen keeps large-text login usable', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final repository = MockAuthRepository();
    final authCubit = AuthCubit(
      signIn: SignInWithCredentials(repository),
      signOut: SignOut(repository),
    );
    addTearDown(authCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: authCubit),
          BlocProvider(create: (_) => AppThemeCubit()),
        ],
        child: MaterialApp(
          theme: AppTheme.light.copyWith(platform: TargetPlatform.iOS),
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsWidgets);
    expect(find.text('Đăng ký ngay'), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsNWidgets(2));
    await tester.ensureVisible(find.byType(CupertinoTextField).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
  });

  for (final light in [false, true]) {
    testWidgets(
      'login footer stays visible in ${light ? "light" : "dark"} mode',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);

        await tester.pumpWidget(
          MyApp(
            authRepository: MockAuthRepository(),
            propertyRepositoryBuilder: mockPropertyRepository,
            roomRepositoryBuilder: mockRoomRepository,
            restoreSession: false,
          ),
        );
        await tester.pumpAndSettle();
        if (light) {
          await tester.tap(find.byTooltip('Chuyển sang giao diện sáng'));
          await tester.pumpAndSettle();
        }

        final tagline = find.text('Nền tảng quản lý nhà trọ thông minh');
        await tester.ensureVisible(tagline);
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(tagline).dy, lessThanOrEqualTo(616));
        expect(find.byIcon(Icons.location_city_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('registration form validates and never claims signup succeeded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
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
    await tester.ensureVisible(find.text('Đăng ký ngay'));
    await tester.tap(find.text('Đăng ký ngay'));
    await tester.pumpAndSettle();

    expect(find.text('Tạo tài khoản mới'), findsOneWidget);
    expect(find.text('Đăng nhập / Đăng ký'), findsNothing);
    expect(
      find.text('Đăng ký chưa được kết nối. Thông tin chưa được lưu.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Tạo tài khoản'));
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập họ và tên.'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nguyễn Minh Anh');
    await tester.enterText(fields.at(1), 'minhanh@example.com');
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'different123');
    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    await tester.enterText(fields.at(3), 'password123');
    await tester.ensureVisible(find.text('Tạo tài khoản'));
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();
    expect(
      find.text('Đăng ký chưa được kết nối. Thông tin chưa được lưu.'),
      findsNWidgets(2),
    );
    expect(find.text('Chào mừng!'), findsOneWidget);

    await tester.ensureVisible(find.text('Đăng nhập').last);
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa có tài khoản?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows validation, loading, auth error, and successful sign-in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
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

    final submit = find.text('Đăng nhập').last;
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Vui lòng nhập email, số điện thoại hoặc tài khoản.'),
      findsOneWidget,
    );
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);

    final identity = find.byType(TextFormField).first;
    final password = find.byType(TextFormField).last;
    await tester.ensureVisible(find.text('Chủ nhà / Quản lý'));
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.enterText(identity, 'admin123');
    await tester.enterText(password, 'wrong123');
    await tester.ensureVisible(find.text('Đăng nhập').last);
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pump();
    expect(find.text('Đang xử lý'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      find.text('Sai tài khoản hoặc mật khẩu. Vui lòng thử lại.'),
      findsOneWidget,
    );

    await tester.enterText(identity, 'admin123');
    await tester.enterText(password, 'admin123');
    await tester.ensureVisible(find.text('Đăng nhập').last);
    await tester.tap(find.text('Đăng nhập').last);
    await tester.pump();
    expect(find.text('Đang xử lý'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Chủ sở hữu!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Finder _heroImage(String assetPath) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.key == const ValueKey('login-hero-image') &&
      widget.image is AssetImage &&
      (widget.image as AssetImage).assetName == assetPath,
);
