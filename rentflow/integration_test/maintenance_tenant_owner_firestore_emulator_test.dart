import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';

const authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9397,
);
const firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8397,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Tenant creates request; Manager processes the shared request; Owner and Tenant see the result',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('FIREBASE_EMULATORS=true is required.');
      }
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      await auth.signOut();

      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      const password = 'Test-only-password-42!';
      final ownerEmail = 'maintenance-owner-$suffix@example.invalid';
      final tenantEmail = 'maintenance-tenant-$suffix@example.invalid';
      final managerEmail = 'maintenance-manager-$suffix@example.invalid';

      Future<void> createVerifiedUser(String email) async {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        await auth.currentUser!.sendEmailVerification();
        final request = await http.getUrl(
          Uri.parse(
            'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
          ),
        );
        final response = await request.close();
        expect(response.statusCode, 200);
        final payload =
            jsonDecode(await utf8.decodeStream(response))
                as Map<String, dynamic>;
        final codes = (payload['oobCodes'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        await auth.applyActionCode(
          codes.lastWhere((code) => code['email'] == email)['oobCode']
              as String,
        );
        await auth.currentUser!.reload();
        await auth.currentUser!.getIdToken(true);
        await auth.signOut();
      }

      await createVerifiedUser(ownerEmail);
      await createVerifiedUser(tenantEmail);
      await auth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: password,
      );
      final ownerUid = auth.currentUser!.uid;
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: tenantEmail,
        password: password,
      );
      final tenantUid = auth.currentUser!.uid;
      await auth.signOut();
      await createVerifiedUser(managerEmail);
      await auth.signInWithEmailAndPassword(
        email: managerEmail,
        password: password,
      );
      final managerUid = auth.currentUser!.uid;
      await auth.signOut();

      Future<void> seed(String path, Map<String, Object?> fields) async {
        final request = await http.patchUrl(
          Uri.parse(
            'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
          ),
        );
        request.headers.set('Authorization', 'Bearer owner');
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({'fields': fields}));
        final response = await request.close();
        expect(
          response.statusCode,
          200,
          reason: await utf8.decodeStream(response),
        );
      }

      Map<String, Object?> str(String value) => {'stringValue': value};
      Map<String, Object?> stamp(DateTime value) => {
        'timestampValue': value.toUtc().toIso8601String(),
      };
      Map<String, Object?> integer(int value) => {'integerValue': '$value'};
      final propertyId = 'maintenance-property-$suffix';
      final roomId = 'maintenance-room-$suffix';
      final profileId = 'maintenance-profile-$suffix';
      final userDocumentId = 'tenant-user-doc-$suffix';
      final contractId = 'maintenance-contract-$suffix';
      final now = DateTime.now().toUtc();

      await seed('Users/$ownerUid', {
        'user_id': str(ownerUid),
        'firebase_uid': str(ownerUid),
        'email': str(ownerEmail),
        'full_name': str('Emulator Owner'),
        'phone_number': str(''),
        'role': str('OWNER'),
        'account_status': str('ACTIVE'),
      });
      await seed('AuthUidMappings/$ownerUid', {
        'user_document_id': str(ownerUid),
        'user_id': str(ownerUid),
      });
      await seed('Users/$userDocumentId', {
        'user_id': str(userDocumentId),
        'firebase_uid': str(tenantUid),
        'email': str(tenantEmail),
        'full_name': str('Emulator Tenant'),
        'phone_number': str(''),
        'role': str('TENANT'),
        'account_status': str('ACTIVE'),
      });
      await seed('AuthUidMappings/$tenantUid', {
        'user_document_id': str(userDocumentId),
        'user_id': str(userDocumentId),
      });
      await seed('Users/$managerUid', {
        'user_id': str(managerUid),
        'firebase_uid': str(managerUid),
        'email': str(managerEmail),
        'full_name': str('Maintenance Manager'),
        'phone_number': str(''),
        'role': str('MANAGER'),
        'account_status': str('ACTIVE'),
      });
      await seed('AuthUidMappings/$managerUid', {
        'user_document_id': str(managerUid),
        'user_id': str(managerUid),
      });
      await seed('Properties/$propertyId', {
        'owner_id': str(ownerUid),
        'property_name': str('Nhà trọ Maintenance Emulator'),
        'address': str('Emulator'),
        'contact_info': {'mapValue': {}},
        'note': str(''),
        'property_status': str('ACTIVE'),
      });
      await seed('Rooms/$roomId', {
        'property_id': str(propertyId),
        'room_number': str('M-101'),
        'area': {'doubleValue': 25.0},
        'base_rent': integer(1000000),
        'room_status': str('OCCUPIED'),
        'note': str(''),
      });
      await seed('Tenants/$profileId', {
        'tenant_id': str(profileId),
        'owner_id': str(ownerUid),
        'user_id': str(userDocumentId),
        'link_status': str('LINKED'),
        'full_name': str('Emulator Tenant'),
        'created_for_contract_id': str(contractId),
      });
      await seed('Contracts/$contractId', {
        'owner_id': str(ownerUid),
        'property_id': str(propertyId),
        'room_id': str(roomId),
        'tenant_id': str(profileId),
        'representative_tenant_id': str(profileId),
        'contract_status': str('ACTIVE'),
        'start_date': stamp(now.subtract(const Duration(days: 10))),
        'end_date': stamp(now.add(const Duration(days: 100))),
      });
      await seed('ContractRoomLocks/$roomId', {
        'owner_id': str(ownerUid),
        'property_id': str(propertyId),
        'room_id': str(roomId),
        'contract_id': str(contractId),
        'updated_at': stamp(now),
      });
      await seed('ManagerAssignments/$managerUid', {
        'owner_id': str(ownerUid),
        'firebase_uid': str(managerUid),
        'user_id': str(managerUid),
        'email': str(managerEmail),
        'full_name': str('Maintenance Manager'),
        'phone_number': str(''),
        'property_ids': {
          'arrayValue': {
            'values': [str(propertyId)],
          },
        },
        'permissions': {
          'arrayValue': {
            'values': [str('maintenance')],
          },
        },
        'status': str('ACTIVE'),
        'account_status': str('ACTIVE'),
      });
      await seed('ManagerAssignments/$managerUid/properties/$propertyId', {
        'owner_id': str(ownerUid),
        'property_id': str(propertyId),
      });

      Future<NavigatorState> launchForCurrentSession() async {
        await tester.pumpWidget(const RentFlowApp());
        await tester.pumpAndSettle(const Duration(seconds: 1));
        return tester.state<NavigatorState>(find.byType(Navigator).first);
      }

      Future<void> pumpUntilVisible(Finder finder) async {
        for (
          var attempt = 0;
          attempt < 40 && finder.evaluate().isEmpty;
          attempt++
        ) {
          await tester.pump(const Duration(milliseconds: 250));
        }
      }

      await auth.signInWithEmailAndPassword(
        email: tenantEmail,
        password: password,
      );
      var navigator = await launchForCurrentSession();
      navigator.pushNamed(AppRoutes.tenantMaintenance);
      await tester.pumpAndSettle();
      expect(find.text('Yêu cầu sửa chữa'), findsOneWidget);
      await tester.tap(find.text('Tạo yêu cầu mới'));
      await tester.pumpAndSettle();
      expect(find.text('Tạo yêu cầu sửa chữa'), findsWidgets);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'Vòi nước rò rỉ liên tục.',
      );
      await tester.tap(find.text('Gửi yêu cầu'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('Đã gửi yêu cầu sửa chữa thành công.'), findsOneWidget);
      final requests = await db
          .collection('MaintenanceRequests')
          .where('tenant_id', isEqualTo: profileId)
          .get(const GetOptions(source: Source.server));
      expect(requests.docs, hasLength(1));
      final createdId = requests.docs.single.id;
      // Surface the shared emulator document ID for cross-role verification.
      // This is generated only in the disposable integration-test emulator.
      // ignore: avoid_print
      print('Shared maintenance request document: $createdId');
      expect(requests.docs.single.get('request_status'), 'PENDING');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await auth.signOut();

      await auth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: password,
      );
      for (final scopedQuery in [
        db.collection('Properties').where('owner_id', isEqualTo: ownerUid),
        db.collection('Tenants').where('owner_id', isEqualTo: ownerUid),
        db
            .collection('MaintenanceRequests')
            .where('property_id', isEqualTo: propertyId),
        db.collection('Rooms').where('property_id', isEqualTo: propertyId),
      ]) {
        try {
          await scopedQuery.get(const GetOptions(source: Source.server));
        } on FirebaseException catch (error) {
          fail('Owner cannot read maintenance scope: ${error.code}.');
        }
      }
      navigator = await launchForCurrentSession();
      navigator.pushNamed(AppRoutes.notifications);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('Yêu cầu sửa chữa mới'), findsOneWidget);
      await tester.tap(find.text('Yêu cầu sửa chữa mới'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
      expect(
        find.text('Vòi nước rò rỉ liên tục.'),
        findsOneWidget,
        reason: find
            .byType(Text)
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .whereType<String>()
            .join(' | '),
      );
      expect(
        (await db.collection('MaintenanceRequests').doc(createdId).get()).get(
          'request_status',
        ),
        'PENDING',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await auth.signOut();

      await auth.signInWithEmailAndPassword(
        email: managerEmail,
        password: password,
      );
      for (final path in [
        'MaintenanceRequests/$createdId',
        'Properties/$propertyId',
        'Rooms/$roomId',
        'Tenants/$profileId',
      ]) {
        final parts = path.split('/');
        try {
          await db
              .collection(parts.first)
              .doc(parts.last)
              .get(const GetOptions(source: Source.server));
        } on FirebaseException catch (error) {
          fail('Manager cannot read $path: ${error.code}.');
        }
      }
      navigator = await launchForCurrentSession();
      navigator.pushNamed(AppRoutes.managerNotifications);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      await pumpUntilVisible(find.text('Yêu cầu sửa chữa mới'));
      expect(
        find.text('Yêu cầu sửa chữa mới'),
        findsOneWidget,
        reason:
            'Manager should receive the assigned-property request in real time. UI: ${tester.widgetList<Text>(find.byType(Text)).map((item) => item.data).whereType<String>().join(' | ')}',
      );
      await tester.tap(find.text('Yêu cầu sửa chữa mới'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(
        find.text('Chi tiết yêu cầu'),
        findsOneWidget,
        reason: 'The notification should open the matching repair request.',
      );
      expect(find.text('Vòi nước rò rỉ liên tục.'), findsOneWidget);
      final managerReadStates = await db
          .collection('ManagerNotificationReads')
          .doc(managerUid)
          .collection('items')
          .where('manager_id', isEqualTo: managerUid)
          .where('is_read', isEqualTo: true)
          .get(const GetOptions(source: Source.server));
      expect(
        managerReadStates.docs,
        hasLength(1),
        reason: 'Read state is saved separately for the signed-in Manager.',
      );
      expect(managerReadStates.docs.single.get('manager_id'), managerUid);
      navigator.pop();
      await tester.pumpAndSettle();
      navigator.pushNamed(AppRoutes.managerMaintenance);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('Yêu cầu sửa chữa'), findsOneWidget);
      expect(find.textContaining('M-101'), findsOneWidget);
      await tester.tap(find.textContaining('M-101'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
      expect(find.text('Emulator Tenant'), findsOneWidget);
      await tester.ensureVisible(find.text('Tiếp nhận xử lý'));
      await tester.tap(find.text('Tiếp nhận xử lý'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(
        (await db.collection('MaintenanceRequests').doc(createdId).get()).get(
          'request_status',
        ),
        'PROCESSING',
      );
      expect(
        (await db.collection('MaintenanceRequests').doc(createdId).get()).get(
          'manager_id',
        ),
        managerUid,
      );
      await tester.ensureVisible(find.text('Đánh dấu hoàn thành'));
      await tester.tap(find.text('Đánh dấu hoàn thành'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(
        (await db.collection('MaintenanceRequests').doc(createdId).get()).get(
          'request_status',
        ),
        'COMPLETED',
      );
      expect(
        (await db.collection('MaintenanceRequests').doc(createdId).get()).get(
          'manager_id',
        ),
        managerUid,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await auth.signOut();

      await auth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: password,
      );
      navigator = await launchForCurrentSession();
      navigator.pushNamed(AppRoutes.maintenance);
      await tester.pump(const Duration(seconds: 2));
      await pumpUntilVisible(find.textContaining('M-101'));
      expect(find.textContaining('M-101'), findsOneWidget);
      expect(find.text('Đã hoàn thành'), findsWidgets);
      await tester.tap(find.textContaining('M-101'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
      expect(find.text('Vòi nước rò rỉ liên tục.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.signOut();

      await auth.signInWithEmailAndPassword(
        email: tenantEmail,
        password: password,
      );
      navigator = await launchForCurrentSession();
      navigator.pushNamed(AppRoutes.tenantMaintenance);
      await tester.pump(const Duration(seconds: 2));
      await pumpUntilVisible(find.text('Nước'));
      expect(
        find.text('Nước'),
        findsOneWidget,
        reason: find
            .byType(Text)
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .whereType<String>()
            .join(' | '),
      );
      await tester.tap(find.text('Nước'));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
      expect(find.text('Vòi nước rò rỉ liên tục.'), findsOneWidget);
      expect(find.text('Đã hoàn thành'), findsWidgets);
      navigator.pop();
      await tester.pump(const Duration(milliseconds: 300));
      navigator.pushNamedAndRemoveUntil(AppRoutes.tenantHome, (_) => false);
      await pumpUntilVisible(find.byTooltip('Thông báo'));
      expect(
        find.byTooltip('Thông báo'),
        findsOneWidget,
        reason: find
            .byType(Text)
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .whereType<String>()
            .join(' | '),
      );
      await tester.tap(find.byTooltip('Thông báo').hitTestable());
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Yêu cầu sửa chữa đã cập nhật'), findsWidgets);
      await tester.tap(find.text('Yêu cầu sửa chữa đã cập nhật').first);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
      expect(find.text('Vòi nước rò rỉ liên tục.'), findsOneWidget);
      expect(find.text('Đã hoàn thành'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.signOut();
    },
  );
}
