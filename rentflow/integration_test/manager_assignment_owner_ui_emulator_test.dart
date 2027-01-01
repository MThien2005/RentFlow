import 'dart:convert';
import 'dart:io';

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

const _authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9198,
);
const _firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8098,
);
const _project = 'demo-rentflow';
const _runId = String.fromEnvironment('MANAGER_UI_RUN_ID');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Owner manages Manager invitation and access from AppRouter UI', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires Firebase Auth and Firestore Emulator.');
    }
    await FirebaseEnvironment.initialize();
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    await auth.signOut();

    final suffix = _runId.isEmpty
        ? DateTime.now().microsecondsSinceEpoch.toString()
        : _runId;
    final ownerEmail = 'manager-owner-ui-$suffix@example.invalid';
    const password = 'Test-only-password-42!';
    await auth.createUserWithEmailAndPassword(
      email: ownerEmail,
      password: password,
    );
    await auth.currentUser!.sendEmailVerification();

    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<Map<String, dynamic>> requestJson(
      String method,
      Uri uri, {
      Map<String, dynamic>? body,
      bool admin = false,
    }) async {
      final request = switch (method) {
        'GET' => await http.getUrl(uri),
        'PATCH' => await http.patchUrl(uri),
        _ => throw ArgumentError.value(method),
      };
      if (admin) request.headers.set('Authorization', 'Bearer owner');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      expect(response.statusCode, inInclusiveRange(200, 299), reason: text);
      return text.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(text) as Map<String, dynamic>;
    }

    final oob = await requestJson(
      'GET',
      Uri.parse(
        'http://127.0.0.1:$_authPort/emulator/v1/projects/$_project/oobCodes',
      ),
    );
    final codes = (oob['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    await auth.applyActionCode(
      codes.lastWhere((item) => item['email'] == ownerEmail)['oobCode']
          as String,
    );
    await auth.currentUser!.reload();
    final ownerId = auth.currentUser!.uid;
    await requestJson(
      'PATCH',
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/Users/$ownerId',
      ),
      admin: true,
      body: {
        'fields': {
          'user_id': {'stringValue': ownerId},
          'firebase_uid': {'stringValue': ownerId},
          'full_name': {'stringValue': 'Owner UI'},
          'email': {'stringValue': ownerEmail},
          'phone_number': {'stringValue': ''},
          'role': {'stringValue': 'OWNER'},
          'account_status': {'stringValue': 'ACTIVE'},
        },
      },
    );
    await requestJson(
      'PATCH',
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/AuthUidMappings/$ownerId',
      ),
      admin: true,
      body: {
        'fields': {
          'user_id': {'stringValue': ownerId},
          'user_document_id': {'stringValue': ownerId},
        },
      },
    );
    final propertyA = 'manager-owner-house-a-$suffix';
    final propertyB = 'manager-owner-house-b-$suffix';
    for (final (id, name) in [
      (propertyA, 'Nhà kiểm thử A'),
      (propertyB, 'Nhà kiểm thử B'),
    ]) {
      await requestJson(
        'PATCH',
        Uri.parse(
          'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/Properties/$id',
        ),
        admin: true,
        body: {
          'fields': {
            'owner_id': {'stringValue': ownerId},
            'property_name': {'stringValue': name},
            'address': {'stringValue': 'Emulator'},
            'property_status': {'stringValue': 'ACTIVE'},
          },
        },
      );
    }

    // Authenticate through the real login UI, then open the Owner route.
    await auth.signOut();
    await tester.pumpWidget(const RentFlowApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Chủ nhà / Quản lý'));
    await tester.pumpAndSettle();
    final loginFields = find.byType(CupertinoTextField);
    await tester.enterText(loginFields.at(0), ownerEmail);
    await tester.enterText(loginFields.at(1), password);
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    for (var attempt = 0; attempt < 30; attempt++) {
      if (find.byType(OwnerDashboardPage).evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(AppRoutes.managers);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 20; attempt++) {
      if (find.text('Quản lý viên').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Quản lý viên'), findsWidgets);
    await tester.tap(find.byTooltip('Thêm quản lý viên'));
    await tester.pumpAndSettle();

    final managerEmail = 'manager-invited-$suffix@example.invalid';
    final formFields = find.byType(TextFormField);
    await tester.enterText(formFields.at(0), managerEmail);
    await tester.enterText(formFields.at(1), 'Manager UI');
    await tester.enterText(formFields.at(2), '0901234567');
    final propertyCheckboxes = find.byType(CheckboxListTile);
    expect(propertyCheckboxes, findsNWidgets(2));
    await tester.tap(propertyCheckboxes.at(0));
    await tester.pump();
    await tester.tap(propertyCheckboxes.at(1));
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(propertyCheckboxes.at(0)).value,
      isTrue,
    );
    expect(
      tester.widget<CheckboxListTile>(propertyCheckboxes.at(1)).value,
      isTrue,
    );
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Thiết lập quyền hạn'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((item) => item.data)
          .whereType<String>()
          .join(' | '),
    );
    final servicesSwitch = find.ancestor(
      of: find.text('Quản lý dịch vụ'),
      matching: find.byType(SwitchListTile),
    );
    final maintenanceSwitch = find.ancestor(
      of: find.text('Xử lý yêu cầu sửa chữa'),
      matching: find.byType(SwitchListTile),
    );
    await tester.ensureVisible(servicesSwitch);
    await tester.tap(servicesSwitch);
    await tester.ensureVisible(maintenanceSwitch);
    await tester.tap(maintenanceSwitch);
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận phân công').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 30; attempt++) {
      if (find.text('Chi tiết quản lý viên').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Chi tiết quản lý viên'), findsOneWidget);

    Future<QueryDocumentSnapshot<Map<String, dynamic>>> invitation() async {
      final query = await firestore
          .collection('ManagerInvitations')
          .where('owner_id', isEqualTo: ownerId)
          .where('email', isEqualTo: managerEmail)
          .get(const GetOptions(source: Source.server));
      expect(query.docs, hasLength(1));
      return query.docs.single;
    }

    var invite = await invitation();
    expect(invite.data()['property_ids'], containsAll([propertyA, propertyB]));
    expect(
      invite.data()['permissions'],
      containsAll(['services', 'maintenance']),
    );
    expect(invite.data()['status'], 'PENDING');
    for (final propertyId in [propertyA, propertyB]) {
      expect(
        (await invite.reference
                .collection('properties')
                .doc(propertyId)
                .get(const GetOptions(source: Source.server)))
            .exists,
        isTrue,
      );
    }

    // Dismiss the one-time invitation-code snackbar before tapping controls
    // near the bottom of the Manager detail screen.
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // Edit the live Firestore invitation and revoke one property through UI.
    await tester.ensureVisible(find.text('Chỉnh sửa quyền'));
    await tester.tap(find.text('Chỉnh sửa quyền'));
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 20; attempt++) {
      if (find.text('Lưu thay đổi').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(
      find.text('Lưu thay đổi'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((item) => item.data)
          .whereType<String>()
          .join(' | '),
    );
    final editServicesSwitch = find.ancestor(
      of: find.text('Quản lý dịch vụ'),
      matching: find.byType(SwitchListTile),
    );
    await tester.ensureVisible(editServicesSwitch);
    await tester.tap(editServicesSwitch);
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(editServicesSwitch).value,
      isFalse,
      reason: 'The Owner permission switch must change before saving.',
    );
    await tester.ensureVisible(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(
      find.text('Đã lưu thay đổi.'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((item) => item.data)
          .whereType<String>()
          .join(' | '),
    );
    invite = await invitation();
    expect(invite.data()['permissions'], isNot(contains('services')));
    expect(invite.data()['permissions'], contains('maintenance'));

    await tester.tap(find.text('Nhà trọ quản lý'));
    await tester.pumpAndSettle();
    final propertyBCheckbox = find.ancestor(
      of: find.text('Nhà kiểm thử B'),
      matching: find.byType(CheckboxListTile),
    );
    await tester.tap(propertyBCheckbox);
    await tester.tap(find.text('Lưu phân công'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    invite = await invitation();
    expect(invite.data()['property_ids'], [propertyA]);
    expect(
      (await invite.reference
              .collection('properties')
              .doc(propertyB)
              .get(const GetOptions(source: Source.server)))
          .exists,
      isFalse,
    );

    await auth.signOut();
    await tester.pumpAndSettle();
  });
}
