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
  defaultValue: 9297,
);
const firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8297,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Owner Maintenance app reads and updates Firestore requests end to end',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');

      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      await auth.signOut();

      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final email = 'maintenance-owner-$suffix@example.invalid';
      const password = 'Test-only-password-42!';
      await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await auth.currentUser!.sendEmailVerification();
      final http = HttpClient();
      addTearDown(() => http.close(force: true));

      final codeRequest = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final codeResponse = await codeRequest.close();
      expect(codeResponse.statusCode, 200);
      final codePayload =
          jsonDecode(await utf8.decodeStream(codeResponse))
              as Map<String, dynamic>;
      final codes = (codePayload['oobCodes'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      await auth.applyActionCode(
        codes.lastWhere((code) => code['email'] == email)['oobCode'] as String,
      );
      await auth.currentUser!.reload();
      await auth.currentUser!.getIdToken(true);
      final ownerId = auth.currentUser!.uid;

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

      Map<String, String> string(String value) => {'stringValue': value};
      Map<String, Object?> timestamp(DateTime value) => {
        'timestampValue': value.toUtc().toIso8601String(),
      };

      final propertyId = 'maintenance-home-$suffix';
      final roomId = 'maintenance-room-$suffix';
      final tenantBusinessId = 'tenant-business-$suffix';
      final acceptId = 'maintenance-accept-$suffix';
      final rejectId = 'maintenance-reject-$suffix';

      await seed('Users/$ownerId', {
        'user_id': string(ownerId),
        'firebase_uid': string(ownerId),
        'email': string(email),
        'full_name': string('Maintenance Owner'),
        'phone_number': string(''),
        'role': string('OWNER'),
        'account_status': string('ACTIVE'),
      });
      await seed('AuthUidMappings/$ownerId', {
        'user_document_id': string(ownerId),
        'user_id': string(ownerId),
      });
      await seed('Properties/$propertyId', {
        'owner_id': string(ownerId),
        'property_name': string('Nhà Emulator Maintenance'),
        'address': string('Địa chỉ Emulator'),
        'contact_info': {'mapValue': {}},
        'note': string(''),
        'property_status': string('ACTIVE'),
      });
      await seed('Rooms/$roomId', {
        'property_id': string(propertyId),
        'room_number': string('M01'),
        'area': {'doubleValue': 28.0},
        'base_rent': {'integerValue': '1000000'},
        'room_status': string('OCCUPIED'),
        'note': string(''),
      });
      await seed('Tenants/$tenantBusinessId', {
        'tenant_id': string(tenantBusinessId),
        'owner_id': string(ownerId),
        'user_id': {'nullValue': null},
        'full_name': string('Tenant Emulator'),
        'phone_number': string('0901234567'),
        'link_status': string('UNLINKED'),
      });

      Future<void> seedRequest(String requestId, String title) =>
          seed('MaintenanceRequests/$requestId', {
            'request_id': string(requestId),
            'property_id': string(propertyId),
            'room_id': string(roomId),
            'tenant_id': string(tenantBusinessId),
            'title': string(title),
            'description': string('Mô tả yêu cầu giả lập trên Emulator.'),
            'request_status': string('PENDING'),
            'created_at': timestamp(DateTime.utc(2026, 12, 1)),
            'completed_at': {'nullValue': null},
            'image_url': string(''),
            'manager_id': string(''),
            'resolution_note': string(''),
          });

      await seedRequest(acceptId, 'Yêu cầu cần tiếp nhận');
      await seedRequest(rejectId, 'Yêu cầu cần từ chối');
      await seed('Properties/maintenance-foreign-$suffix', {
        'owner_id': string('different-owner'),
        'property_name': string('Nhà ngoài phạm vi'),
        'address': string('Địa chỉ khác'),
        'contact_info': {'mapValue': {}},
        'note': string(''),
        'property_status': string('ACTIVE'),
      });
      await seed('MaintenanceRequests/maintenance-foreign-$suffix', {
        'request_id': string('maintenance-foreign-$suffix'),
        'property_id': string('maintenance-foreign-$suffix'),
        'room_id': string('foreign-room'),
        'tenant_id': string('foreign-tenant'),
        'title': string('Không được hiển thị'),
        'description': string('Yêu cầu thuộc Owner khác.'),
        'request_status': string('PENDING'),
        'created_at': timestamp(DateTime.utc(2026, 12, 2)),
        'completed_at': {'nullValue': null},
        'image_url': string(''),
        'manager_id': string(''),
        'resolution_note': string(''),
      });

      // The default RentFlowApp provider is the Firestore repository. This
      // exercises the real app dependency injection and Router.
      await tester.pumpWidget(const RentFlowApp());
      await tester.pumpAndSettle(const Duration(seconds: 1));
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.pushNamed(AppRoutes.maintenance);
      await tester.pumpAndSettle();

      expect(find.text('Yêu cầu sửa chữa'), findsOneWidget);
      expect(find.text('Yêu cầu cần tiếp nhận'), findsOneWidget);
      expect(find.text('Yêu cầu cần từ chối'), findsOneWidget);
      expect(find.text('Không được hiển thị'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'cần từ chối');
      await tester.pumpAndSettle();
      expect(find.text('Yêu cầu cần từ chối'), findsOneWidget);
      expect(find.text('Yêu cầu cần tiếp nhận'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();

      Future<void> confirmAction(
        String label,
        String requestId,
        String expectedStatus,
      ) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xác nhận'));
        await tester.pump();
        final statusStream = firestore
            .collection('MaintenanceRequests')
            .doc(requestId)
            .snapshots()
            .firstWhere(
              (snapshot) => snapshot.get('request_status') == expectedStatus,
            );
        try {
          await tester.runAsync(
            () => statusStream.timeout(const Duration(seconds: 15)),
          );
        } catch (_) {
          await tester.pumpAndSettle();
          final visibleText = tester
              .widgetList<Text>(find.byType(Text))
              .map((widget) => widget.data ?? '')
              .where((value) => value.isNotEmpty)
              .join(' | ');
          fail('Expected $expectedStatus after $label. UI: $visibleText');
        }
        await tester.pumpAndSettle();
      }

      await tester.tap(find.textContaining(acceptId));
      await tester.pumpAndSettle();
      expect(find.text('Tenant Emulator'), findsOneWidget);
      expect(find.text('Nhà Emulator Maintenance'), findsOneWidget);
      expect(find.text('M01'), findsOneWidget);
      await confirmAction('Tiếp nhận xử lý', acceptId, 'PROCESSING');
      expect(
        (await firestore
                .collection('MaintenanceRequests')
                .doc(acceptId)
                .get(const GetOptions(source: Source.server)))
            .get('request_status'),
        'PROCESSING',
      );
      await confirmAction('Đánh dấu hoàn thành', acceptId, 'COMPLETED');
      final completed = await firestore
          .collection('MaintenanceRequests')
          .doc(acceptId)
          .get(const GetOptions(source: Source.server));
      expect(completed.get('request_status'), 'COMPLETED');
      expect(completed.get('completed_at'), isA<Timestamp>());

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Đã hoàn thành'), findsWidgets);
      await tester.tap(find.textContaining(rejectId));
      await tester.pumpAndSettle();
      await confirmAction('Từ chối yêu cầu', rejectId, 'REJECTED');
      expect(
        (await firestore
                .collection('MaintenanceRequests')
                .doc(rejectId)
                .get(const GetOptions(source: Source.server)))
            .get('request_status'),
        'REJECTED',
      );
      await auth.signOut();
    },
  );
}
