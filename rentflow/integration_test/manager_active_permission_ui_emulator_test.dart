import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import 'package:rentflow/features/manager/dashboard/presentation/pages/manager_dashboard_page.dart';

const _runId = String.fromEnvironment('MANAGER_UI_RUN_ID');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Owner updates active Manager scope and suspends/reactivates access',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators || _runId.isEmpty) {
        fail('Use Auth/Firestore Emulator and MANAGER_UI_RUN_ID.');
      }
      await FirebaseEnvironment.initialize();
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final ownerEmail = 'manager-owner-ui-$_runId@example.invalid';
      final managerEmail = 'manager-invited-$_runId@example.invalid';
      const password = 'Test-only-password-42!';

      Future<void> loginThroughUi(String email, String secret) async {
        if (find.text('Chủ nhà / Quản lý').evaluate().isNotEmpty) {
          await tester.tap(find.text('Chủ nhà / Quản lý'));
          await tester.pumpAndSettle();
        }
        final fields = find.byType(CupertinoTextField);
        await tester.enterText(fields.at(0), email);
        await tester.enterText(fields.at(1), secret);
        await tester.tap(find.text('Đăng nhập'));
        for (var attempt = 0; attempt < 40; attempt++) {
          if (find.byType(OwnerDashboardPage).evaluate().isNotEmpty ||
              find.byType(ManagerDashboardPage).evaluate().isNotEmpty) {
            break;
          }
          await tester.pump(const Duration(milliseconds: 250));
        }
      }

      await auth.signOut();
      await tester.pumpWidget(const RentFlowApp());
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await loginThroughUi(ownerEmail, password);
      expect(find.byType(OwnerDashboardPage), findsOneWidget);
      final ownerId = auth.currentUser!.uid;
      final assignments = await firestore
          .collection('ManagerAssignments')
          .where('owner_id', isEqualTo: ownerId)
          .where('email', isEqualTo: managerEmail)
          .get(const GetOptions(source: Source.server));
      expect(assignments.docs, hasLength(1));
      final managerId = assignments.docs.single.id;
      final assignmentRef = firestore
          .collection('ManagerAssignments')
          .doc(managerId);

      Future<void> openManagerDetails() async {
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .pushNamed(AppRoutes.managerDetails, arguments: managerId);
        await tester.pumpAndSettle(const Duration(seconds: 1));
        for (var attempt = 0; attempt < 30; attempt++) {
          if (find.text('Chỉnh sửa quyền').evaluate().isNotEmpty) break;
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
        expect(
          find.text('Chỉnh sửa quyền'),
          findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((item) => item.data)
              .whereType<String>()
              .join(' | '),
        );
      }

      await openManagerDetails();
      Future<void> setServicesPermission(bool enabled) async {
        await tester.ensureVisible(find.text('Chỉnh sửa quyền'));
        await tester.tap(find.text('Chỉnh sửa quyền'));
        await tester.pumpAndSettle();
        final permission = find.ancestor(
          of: find.text('Quản lý dịch vụ'),
          matching: find.byType(SwitchListTile),
        );
        final current = tester.widget<SwitchListTile>(permission).value;
        if (current != enabled) await tester.tap(permission);
        await tester.ensureVisible(find.text('Lưu thay đổi'));
        await tester.tap(find.text('Lưu thay đổi').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xác nhận').last);
        await tester.pumpAndSettle(const Duration(seconds: 1));
        final refreshed = await assignmentRef.get(
          const GetOptions(source: Source.server),
        );
        final permissions = (refreshed.data()?['permissions'] as List<dynamic>)
            .cast<String>();
        expect(permissions.contains('services'), enabled);
      }

      await setServicesPermission(true);
      final assignmentNoticeId = '${managerId}_ASSIGNMENT_UPDATED';
      await auth.signOut();
      await tester.pumpAndSettle();
      await loginThroughUi(managerEmail, 'Manager-test-password-42!');
      expect(find.byType(ManagerDashboardPage), findsOneWidget);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(AppRoutes.managerNotifications);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(
        find.text('Phân công hoặc quyền đã thay đổi'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((item) => item.data)
            .whereType<String>()
            .join(' | '),
      );
      await tester.tap(find.text('Phân công hoặc quyền đã thay đổi'));
      await tester.pumpAndSettle();
      final noticeRead = await firestore
          .collection('Notifications')
          .doc(assignmentNoticeId)
          .get(const GetOptions(source: Source.server));
      expect(noticeRead.data()?['is_read'], isTrue);
      await auth.signOut();
      await tester.pumpAndSettle();
      await loginThroughUi(ownerEmail, password);
      expect(find.byType(OwnerDashboardPage), findsOneWidget);
      await openManagerDetails();
      await setServicesPermission(false);

      await tester.tap(find.text('Nhà trọ quản lý'));
      await tester.pumpAndSettle();
      final propertyB = find.ancestor(
        of: find.text('Nhà kiểm thử B'),
        matching: find.byType(CheckboxListTile),
      );
      await tester.ensureVisible(propertyB);
      final propertyBCheckbox = find.descendant(
        of: propertyB,
        matching: find.byType(Checkbox),
      );
      expect(propertyBCheckbox, findsOneWidget);
      await tester.tap(propertyBCheckbox);
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(propertyB).value,
        isTrue,
        reason: 'The active Manager property selector must add property B.',
      );
      await tester.tap(find.text('Lưu phân công'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận').last);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(
        (await assignmentRef.get(
          const GetOptions(source: Source.server),
        )).data()?['property_ids'],
        containsAll([
          'manager-owner-house-a-$_runId',
          'manager-owner-house-b-$_runId',
        ]),
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((item) => item.data)
            .whereType<String>()
            .join(' | '),
      );

      await tester.tap(find.text('Nhà trọ quản lý'));
      await tester.pumpAndSettle();
      final propertyBToRemove = find.ancestor(
        of: find.text('Nhà kiểm thử B'),
        matching: find.byType(CheckboxListTile),
      );
      await tester.tap(propertyBToRemove);
      await tester.tap(find.text('Lưu phân công'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận').last);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(
        (await assignmentRef.get(
          const GetOptions(source: Source.server),
        )).data()?['property_ids'],
        ['manager-owner-house-a-$_runId'],
      );

      await tester.tap(find.text('Tạm khóa tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận').last);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(
        (await assignmentRef.get(
          const GetOptions(source: Source.server),
        )).data()?['status'],
        'SUSPENDED',
      );

      await auth.signOut();
      await tester.pumpAndSettle();
      await loginThroughUi(managerEmail, 'Manager-test-password-42!');
      expect(find.byType(ManagerDashboardPage), findsNothing);

      await auth.signOut();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const RentFlowApp());
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await loginThroughUi(ownerEmail, password);
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(AppRoutes.managerDetails, arguments: managerId);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.ensureVisible(find.text('Kích hoạt lại'));
      await tester.tap(find.text('Kích hoạt lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận').last);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(
        (await assignmentRef.get(
          const GetOptions(source: Source.server),
        )).data()?['status'],
        'ACTIVE',
      );

      await auth.signOut();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const RentFlowApp());
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await loginThroughUi(managerEmail, 'Manager-test-password-42!');
      expect(find.byType(ManagerDashboardPage), findsOneWidget);
    },
  );
}
