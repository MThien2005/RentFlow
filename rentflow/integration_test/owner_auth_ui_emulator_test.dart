import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_dashboard_page.dart';

const _authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const _firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> seedDocument(
    String collection,
    String id,
    Map<String, dynamic> fields,
  ) async {
    final http = HttpClient();
    try {
      final request = await http.patchUrl(
        Uri.parse(
          'http://127.0.0.1:$_firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$collection/$id',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'fields': fields}));
      final response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
    } finally {
      http.close();
    }
  }

  Future<List<Map<String, dynamic>>> queryDocuments(
    String collection,
    String field,
    String value,
  ) async {
    final http = HttpClient();
    try {
      final request = await http.postUrl(
        Uri.parse(
          'http://127.0.0.1:$_firestorePort/v1/projects/demo-rentflow/databases/(default)/documents:runQuery',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'structuredQuery': {
            'from': [
              {'collectionId': collection},
            ],
            'where': {
              'fieldFilter': {
                'field': {'fieldPath': field},
                'op': 'EQUAL',
                'value': {'stringValue': value},
              },
            },
          },
        }),
      );
      final response = await request.close();
      expect(response.statusCode, 200);
      final results = jsonDecode(await utf8.decodeStream(response)) as List;
      return results
          .where((result) => result['document'] != null)
          .map((result) => result['document'] as Map<String, dynamic>)
          .toList();
    } finally {
      http.close();
    }
  }

  setUpAll(() async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    await seedDocument('AuthRegistrationSettings', 'tenant', {
      'enabled': {'booleanValue': true},
    });
    await seedDocument('AuthRegistrationSettings', 'owner', {
      'enabled': {'booleanValue': true},
    });
  });

  Future<String> register(WidgetTester tester, {required bool owner}) async {
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    await auth.signOut();
    await tester.pumpWidget(const RentFlowApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    if (owner) {
      await tester.tap(find.text('Chủ nhà / Quản lý'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Đăng ký ngay'));
    await tester.tap(find.text('Đăng ký ngay'));
    await tester.pumpAndSettle();
    final email =
        'user-ui-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    final fields = find.byType(CupertinoTextField);
    expect(fields, findsNWidgets(owner ? 4 : 5));
    await tester.enterText(fields.at(0), 'Owner UI');
    await tester.enterText(fields.at(1), email);
    if (!owner) await tester.enterText(fields.at(2), '0900000000');
    await tester.enterText(fields.at(owner ? 2 : 3), 'Test-only-password-42!');
    await tester.enterText(fields.at(owner ? 3 : 4), 'Test-only-password-42!');
    await tester.ensureVisible(find.text('Tạo tài khoản'));
    await tester.tap(find.text('Tạo tài khoản'));
    for (
      var i = 0;
      i < 30 && find.text('Xác minh email').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Xác minh email'), findsOneWidget);
    expect(find.text('Kiểm tra và hoàn tất'), findsNothing);
    expect(find.text('Họ và tên'), findsNothing);
    final uid = auth.currentUser!.uid;
    expect(await queryDocuments('Users', 'firebase_uid', uid), isEmpty);
    final http = HttpClient();
    try {
      final request = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$_authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final response = await request.close();
      expect(response.statusCode, 200);
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
      final codes = (body['oobCodes'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      await auth.applyActionCode(
        codes.lastWhere((code) => code['email'] == email)['oobCode'] as String,
      );
    } finally {
      http.close();
    }
    return uid;
  }

  testWidgets('Owner registers after verification and reaches the dashboard', (
    tester,
  ) async {
    final uid = await register(tester, owner: true);
    for (
      var i = 0;
      i < 30 && find.byType(OwnerDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    final users = await queryDocuments('Users', 'firebase_uid', uid);
    expect(users, hasLength(1));
    final fields = users.single['fields'] as Map<String, dynamic>;
    expect(fields['role']['stringValue'], 'OWNER');
    expect(fields['account_status']['stringValue'], 'ACTIVE');
    expect(fields['phone_number']['stringValue'], '');
    final mappings = await queryDocuments('AuthUidMappings', 'user_id', uid);
    expect(mappings, hasLength(1));
    expect(
      (mappings.single['fields'] as Map)['user_document_id']['stringValue'],
      uid,
    );
    expect(await queryDocuments('Tenants', 'user_id', uid), isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const RentFlowApp());
    for (
      var i = 0;
      i < 30 && find.byType(OwnerDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final email = auth.currentUser!.email!;
    await auth.signOut();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const RentFlowApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final loginFields = find.byType(CupertinoTextField);
    await tester.enterText(loginFields.at(0), email);
    await tester.enterText(loginFields.at(1), 'Test-only-password-42!');
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    for (
      var i = 0;
      i < 30 && find.byType(OwnerDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
  });

  testWidgets('Manually provisioned Owner reaches the dashboard', (
    tester,
  ) async {
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    await auth.signOut();
    final email =
        'owner-manual-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: email,
      password: 'Test-only-password-42!',
    );
    await auth.currentUser!.sendEmailVerification();
    final http = HttpClient();
    try {
      final request = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$_authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final response = await request.close();
      expect(response.statusCode, 200);
      final body =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
      final codes = (body['oobCodes'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      await auth.applyActionCode(
        codes.lastWhere((code) => code['email'] == email)['oobCode'] as String,
      );
      await auth.currentUser!.reload();
    } finally {
      http.close();
    }
    final uid = auth.currentUser!.uid;
    await seedDocument('Users', uid, {
      'user_id': {'stringValue': uid},
      'firebase_uid': {'stringValue': uid},
      'full_name': {'stringValue': 'Manual Owner'},
      'email': {'stringValue': email},
      'role': {'stringValue': 'OWNER'},
      'account_status': {'stringValue': 'ACTIVE'},
    });
    await seedDocument('AuthUidMappings', uid, {
      'user_id': {'stringValue': uid},
      'user_document_id': {'stringValue': uid},
    });
    await tester.pumpWidget(const RentFlowApp());
    for (
      var i = 0;
      i < 30 && find.byType(OwnerDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    final users = await queryDocuments('Users', 'firebase_uid', uid);
    expect(users, hasLength(1));
    final fields = users.single['fields'] as Map<String, dynamic>;
    expect(fields['full_name']['stringValue'], 'Manual Owner');
    expect(fields['role']['stringValue'], 'OWNER');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const RentFlowApp());
    for (
      var i = 0;
      i < 30 && find.byType(OwnerDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    await FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).signOut();
    await tester.pumpAndSettle();
  });

  testWidgets('Tenant registers without a rental profile and can sign in', (
    tester,
  ) async {
    final uid = await register(tester, owner: false);
    for (
      var i = 0;
      i < 30 && find.byType(TenantDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(TenantDashboardPage), findsOneWidget);
    final users = await queryDocuments('Users', 'firebase_uid', uid);
    expect(users, hasLength(1));
    final documentId = (users.single['name'] as String).split('/').last;
    final tenants = await queryDocuments('Tenants', 'user_id', documentId);
    expect(tenants, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const RentFlowApp());
    for (
      var i = 0;
      i < 30 && find.byType(TenantDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(TenantDashboardPage), findsOneWidget);
    final context = tester.element(find.byType(TenantDashboardPage));
    Navigator.of(context).pushNamed(AppRoutes.tenantHome);
    await tester.pumpAndSettle();
    expect(find.byType(TenantDashboardPage), findsOneWidget);
    expect(
      find.text('Tài khoản của bạn chưa có hồ sơ thuê được liên kết.'),
      findsOneWidget,
    );
    final pendingContext = tester.element(find.byType(TenantDashboardPage));
    Navigator.of(pendingContext).pushNamed(AppRoutes.ownerDashboard);
    await tester.pumpAndSettle();
    expect(find.byType(OwnerDashboardPage), findsNothing);

    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final email = auth.currentUser!.email!;
    await auth.signOut();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const RentFlowApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final loginFields = find.byType(CupertinoTextField);
    expect(loginFields, findsNWidgets(2));
    await tester.enterText(loginFields.at(0), email);
    await tester.enterText(loginFields.at(1), 'Test-only-password-42!');
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    for (
      var i = 0;
      i < 30 && find.byType(TenantDashboardPage).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(TenantDashboardPage), findsOneWidget);
    expect(find.byType(OwnerDashboardPage), findsNothing);
    await auth.signOut();
    await tester.pumpAndSettle();
  });
}
