import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/router/owner_sections.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_state.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/other_functions_page.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_placeholder_page.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/payment/presentation/pages/owner_payment_setup_page.dart';
import 'package:rentflow/features/payment/domain/entities/payos_payment.dart';
import 'package:rentflow/features/payment/domain/repositories/payos_payment_repository.dart';
import 'package:rentflow/features/payment/presentation/bloc/payos_payment_cubit.dart';

void main() {
  for (final theme in [AppTheme.dark, AppTheme.light]) {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets(
        'owner other functions uses grouped routes in ${theme.brightness.name} mode on ${platform.name}',
        (tester) async {
          final navigatorKey = GlobalKey<NavigatorState>();
          final openedRoutes = <String>[];
          tester.view.physicalSize = const Size(390, 1600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              navigatorKey: navigatorKey,
              theme: theme.copyWith(platform: platform),
              home: const OwnerPlaceholderPage(section: OwnerSections.more),
              onGenerateRoute: (settings) {
                openedRoutes.add(settings.name!);
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('Route opened')),
                );
              },
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Chức năng khác'), findsOneWidget);
          expect(find.text('Quản lý vận hành'), findsOneWidget);
          expect(find.text('Quản lý nhân sự'), findsOneWidget);
          expect(find.text('Thống kê & báo cáo'), findsOneWidget);
          expect(find.text('Hỗ trợ & thông tin'), findsOneWidget);
          expect(find.text('Thanh toán'), findsOneWidget);
          expect(find.text('Hồ sơ & tài liệu'), findsOneWidget);
          expect(find.text('Công cụ quản lý mở rộng'), findsNothing);
          expect(find.text('Đang hoàn thiện'), findsNothing);
          expect(
            find.text('Quản lý dịch vụ và đơn giá áp dụng'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          final routeByLabel = <String, String>{
            'Dịch vụ': AppRoutes.services,
            'Ghi chỉ số điện nước': AppRoutes.rooms,
            'Hóa đơn': AppRoutes.bills,
            'Yêu cầu sửa chữa': AppRoutes.maintenance,
            'Nhân viên': AppRoutes.managers,
            'Phân công & phân quyền': AppRoutes.managers,
            'Doanh thu': AppRoutes.revenue,
            'Thiết lập thanh toán online': AppRoutes.paymentSetup,
            'Tải lên hợp đồng': AppRoutes.contractDocuments,
          };
          for (final entry in routeByLabel.entries) {
            final item = find.text(entry.key).last;
            await tester.ensureVisible(item);
            await tester.tap(item);
            await tester.pumpAndSettle();
            expect(openedRoutes.last, entry.value);
            expect(find.text('Route opened'), findsOneWidget);
            navigatorKey.currentState!.pop();
            await tester.pumpAndSettle();
          }

          await tester.ensureVisible(find.text('Đăng xuất'));
          await tester.tap(find.text('Đăng xuất').last);
          await tester.pumpAndSettle();
          expect(find.text('Đăng xuất?'), findsOneWidget);
          await tester.tap(find.text('Hủy'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('manager only sees granted operational items and support', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final assignment = ManagerAssignment(
      id: 'manager-user',
      ownerId: 'owner-user',
      fullName: 'Manager',
      email: 'manager@example.com',
      phone: '',
      propertyId: 'property-1',
      permissions: {ManagerPermission.bills, ManagerPermission.utilityReadings},
      status: ManagerStatus.active,
      createdAt: DateTime(2026),
    );
    final access = ManagerAccess(assignment: assignment, propertyName: 'TQB');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: OtherFunctionsPage(
          managerMode: true,
          managerPermissions: access.assignment.permissions
              .map((permission) => permission.name)
              .toSet(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hóa đơn'), findsOneWidget);
    expect(find.text('Ghi chỉ số điện nước'), findsOneWidget);
    expect(find.text('Dịch vụ'), findsNothing);
    expect(find.text('Yêu cầu sửa chữa'), findsNothing);
    expect(find.text('Quản lý nhân sự'), findsNothing);
    expect(find.text('Thống kê & báo cáo'), findsNothing);
    expect(find.text('Thanh toán'), findsNothing);
    expect(find.text('Hồ sơ & tài liệu'), findsNothing);
    expect(find.text('Hỗ trợ & thông tin'), findsOneWidget);
    expect(find.text('Đăng xuất'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'payment setup shows API-backed channel state without fake success',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: BlocProvider(
            create: (_) => PayosPaymentCubit(_DisconnectedPayosRepository()),
            child: const OwnerPaymentSetupPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa kết nối'), findsNWidgets(2));
      expect(find.text('Bật thanh toán online'), findsOneWidget);
      final toggle = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile).first,
      );
      expect(toggle.value, isFalse);
      expect(toggle.onChanged, isNull);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('logout confirmation uses AuthCubit sign out', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MockAuthRepository();
    final authCubit = AuthCubit(
      signIn: SignInWithCredentials(repository),
      signOut: SignOut(repository),
    );
    addTearDown(authCubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: authCubit,
          child: const OtherFunctionsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (
      var index = 0;
      index < 8 && find.text('Đăng xuất').evaluate().isEmpty;
      index++
    ) {
      await tester.drag(
        find.byKey(const ValueKey('other-functions-list')),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Đăng xuất').first);
    await tester.tap(find.text('Đăng xuất').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(authCubit.state, isA<AuthUnauthenticated>());
  });
}

class _DisconnectedPayosRepository implements PayosPaymentRepository {
  @override
  Future<PayosOwnerChannel> getOwnerChannel() async => const PayosOwnerChannel(
    connected: false,
    enabled: false,
    connectionStatus: 'NOT_CONNECTED',
  );

  @override
  Future<PayosOwnerChannel> connectOwnerChannel({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) async => throw StateError('not used');
  @override
  Future<void> disconnect() async => throw StateError('not used');
  @override
  Future<PayosPaymentStatus> getPaymentStatus(String invoiceId) async =>
      throw StateError('not used');
  @override
  Future<PayosPaymentStatus> cancelCheckout(String invoiceId) async =>
      throw StateError('not used');
  @override
  Future<PayosCheckout> createCheckout(String invoiceId) async =>
      throw StateError('not used');
  @override
  Future<PayosOwnerChannel> setEnabled(bool enabled) async =>
      throw StateError('not used');
}
