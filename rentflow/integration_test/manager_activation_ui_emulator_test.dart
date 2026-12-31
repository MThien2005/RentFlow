import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/manager/dashboard/presentation/pages/manager_dashboard_page.dart';

const _authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9198,
);
const _firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8098,
);
const _runId = String.fromEnvironment('MANAGER_UI_RUN_ID');
const _project = 'demo-rentflow';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('invited Manager activates, verifies email and signs in', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators || _runId.isEmpty) {
      fail('Use Auth/Firestore Emulator and MANAGER_UI_RUN_ID.');
    }
    await FirebaseEnvironment.initialize();
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    await auth.signOut();

    final managerEmail = 'manager-invited-$_runId@example.invalid';
    final http = HttpClient();
    addTearDown(() => http.close(force: true));

    Future<Map<String, dynamic>> getJson(Uri uri, {bool admin = false}) async {
      final request = await http.getUrl(uri);
      if (admin) request.headers.set('Authorization', 'Bearer owner');
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      expect(response.statusCode, inInclusiveRange(200, 299), reason: text);
      return jsonDecode(text) as Map<String, dynamic>;
    }

    // Read only the emulator-created invite code as test setup. The Manager
    // enters it through the real activation form; all writes use the app SDK.
    final invitationList = await getJson(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/ManagerInvitations?pageSize=1000',
      ),
      admin: true,
    );
    final invitations = (invitationList['documents'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final invite = invitations.singleWhere(
      (document) =>
          (document['fields'] as Map<String, dynamic>)['email']?['stringValue'] ==
              managerEmail &&
          (document['fields'] as Map<String, dynamic>)['status']?['stringValue'] ==
              'PENDING',
    );
    final inviteCode = (invite['name'] as String).split('/').last;
    final ownerId =
        (invite['fields'] as Map<String, dynamic>)['owner_id']['stringValue']
            as String;

    await tester.pumpWidget(const RentFlowApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kích hoạt tài khoản nhân viên'));
    await tester.pumpAndSettle();
    expect(find.text('Kích hoạt tài khoản nhân viên'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'invalid-code');
    await tester.enterText(fields.at(1), managerEmail);
    await tester.enterText(fields.at(2), 'Manager-test-password-42!');
    await tester.tap(find.text('Tôi đã xác minh email — kích hoạt'));
    await tester.pumpAndSettle();
    expect(find.text('Mã kích hoạt không hợp lệ.'), findsOneWidget);

    await tester.enterText(fields.at(0), inviteCode);
    await tester.tap(find.text('Tạo tài khoản / gửi email xác minh'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.textContaining('Đã gửi email xác minh.'), findsOneWidget);

    if (!auth.currentUser!.emailVerified) {
      final oob = await getJson(
        Uri.parse(
          'http://127.0.0.1:$_authPort/emulator/v1/projects/$_project/oobCodes',
        ),
      );
      final codes = (oob['oobCodes'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final verificationCode = codes.lastWhere(
        (item) => item['email'] == managerEmail,
      )['oobCode'] as String;
      await auth.applyActionCode(verificationCode);
      await auth.currentUser!.reload();
    }
    expect(auth.currentUser!.emailVerified, isTrue);

    await tester.ensureVisible(
      find.text('Tôi đã xác minh email — kích hoạt'),
    );
    await tester.tap(find.text('Tôi đã xác minh email — kích hoạt'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final usedInvite = await getJson(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/ManagerInvitations/$inviteCode',
      ),
      admin: true,
    );
    expect(
      ((usedInvite['fields'] as Map<String, dynamic>)['status']
          as Map<String, dynamic>)['stringValue'],
      'USED',
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((item) => item.data)
          .whereType<String>()
          .join(' | '),
    );

    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    final loginFields = find.byType(CupertinoTextField);
    await tester.enterText(loginFields.at(0), managerEmail);
    await tester.enterText(loginFields.at(1), 'Manager-test-password-42!');
    await tester.tap(find.text('Đăng nhập'));
    for (var attempt = 0; attempt < 40; attempt++) {
      if (find.byType(ManagerDashboardPage).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.byType(ManagerDashboardPage), findsOneWidget);

    final managerUid = auth.currentUser!.uid;
    final assignment = await firestore
        .collection('ManagerAssignments')
        .doc(managerUid)
        .get(const GetOptions(source: Source.server));
    expect(assignment.data()?['owner_id'], ownerId);
    expect(assignment.data()?['property_ids'], [
      'manager-owner-house-a-$_runId',
    ]);
    expect(assignment.data()?['permissions'], contains('maintenance'));
    expect(assignment.data()?['permissions'], isNot(contains('services')));
  });
}
