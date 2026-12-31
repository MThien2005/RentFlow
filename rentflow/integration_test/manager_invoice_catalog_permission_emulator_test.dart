import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/assignment/data/repositories/firestore_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/repositories/manager_assignment_repository.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const authPort = int.fromEnvironment(
    'FIREBASE_AUTH_EMULATOR_PORT',
    defaultValue: 9099,
  );
  const firestorePort = int.fromEnvironment(
    'FIRESTORE_EMULATOR_PORT',
    defaultValue: 8089,
  );

  testWidgets(
    'AppRouter loads invoice catalog with bills-only Manager and legacy application',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires Firebase Emulators.');
      }
      await FirebaseEnvironment.initialize();
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final email = 'bills-manager-$suffix@example.invalid';
      const password = 'Manager-bills-emulator-42!';
      await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await auth.currentUser!.sendEmailVerification();
      final response = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final codeResponse = await response.close();
      final payload =
          jsonDecode(await utf8.decodeStream(codeResponse))
              as Map<String, dynamic>;
      final code =
          (payload['oobCodes'] as List<dynamic>)
                  .cast<Map<String, dynamic>>()
                  .lastWhere((item) => item['email'] == email)['oobCode']
              as String;
      await auth.applyActionCode(code);
      await auth.currentUser!.reload();
      await auth.currentUser!.getIdToken(true);
      final managerId = auth.currentUser!.uid;
      final ownerId = 'invoice-owner-$suffix';
      const tenantId = 'invoice-tenant-profile';
      final propertyId = 'invoice-property-$suffix';
      final roomId = 'invoice-room-$suffix';
      final contractId = 'invoice-contract-$suffix';
      final serviceId = 'legacy-room-service-$suffix';
      final applicationId = 'legacy-application-$suffix';
      final current = DateTime.now();
      final currentPeriod =
          '${current.month.toString().padLeft(2, '0')}/${current.year}';
      final currentKey =
          '${current.year}${current.month.toString().padLeft(2, '0')}';

      Map<String, Object?> encode(Object? value) {
        if (value == null) return {'nullValue': null};
        if (value is String) return {'stringValue': value};
        if (value is bool) return {'booleanValue': value};
        if (value is int) return {'integerValue': '$value'};
        if (value is DateTime) {
          return {'timestampValue': value.toUtc().toIso8601String()};
        }
        if (value is List) {
          return {
            'arrayValue': {'values': value.map(encode).toList()},
          };
        }
        throw ArgumentError.value(value);
      }

      Future<void> seed(String path, Map<String, Object?> fields) async {
        final request = await http.patchUrl(
          Uri.parse(
            'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
          ),
        );
        request.headers.set('Authorization', 'Bearer owner');
        request.headers.contentType = ContentType.json;
        request.write(
          jsonEncode({
            'fields': fields.map((key, value) => MapEntry(key, encode(value))),
          }),
        );
        final result = await request.close();
        expect(result.statusCode, 200, reason: await utf8.decodeStream(result));
      }

      await seed('Users/$ownerId', {
        'user_id': ownerId,
        'firebase_uid': ownerId,
        'email': 'owner-$suffix@example.invalid',
        'full_name': 'Owner',
        'role': 'OWNER',
        'account_status': 'ACTIVE',
      });
      await seed('Users/$managerId', {
        'user_id': managerId,
        'firebase_uid': managerId,
        'email': email,
        'full_name': 'Bills Manager',
        'role': 'MANAGER',
        'account_status': 'ACTIVE',
      });
      await seed('AuthUidMappings/$ownerId', {
        'user_id': ownerId,
        'user_document_id': ownerId,
      });
      await seed('AuthUidMappings/$managerId', {
        'user_id': managerId,
        'user_document_id': managerId,
      });
      await seed('Properties/$propertyId', {
        'owner_id': ownerId,
        'property_name': 'Assigned TQB',
        'address': 'Emulator',
        'property_status': 'ACTIVE',
      });
      await seed('Rooms/$roomId', {
        'property_id': propertyId,
        'room_number': 'P301',
        'area': 25,
        'base_rent': 3000000,
        'room_status': 'OCCUPIED',
        'note': '',
      });
      await seed('Contracts/$contractId', {
        'owner_id': ownerId,
        'property_id': propertyId,
        'room_id': roomId,
        'tenant_id': tenantId,
        'representative_tenant_id': tenantId,
        'contract_status': 'ACTIVE',
        'start_date': DateTime.utc(2020),
        'end_date': DateTime.utc(2035),
        'monthly_rent': 3000000,
        'occupant_count': 1,
        'deposit_amount': 0,
        'note': '',
      });
      await seed('Tenants/$tenantId', {
        'owner_id': ownerId,
        'tenant_id': tenantId,
        'created_for_contract_id': contractId,
        'full_name': 'Tenant Invoice',
        'phone_number': '0900000000',
        'email': '',
        'user_id': null,
        'link_status': 'UNLINKED',
      });
      await seed('ManagerAssignments/$managerId', {
        'owner_id': ownerId,
        'firebase_uid': managerId,
        'user_id': managerId,
        'email': email,
        'full_name': 'Bills Manager',
        'phone_number': '',
        'property_ids': [propertyId],
        // Bills-only Managers may use confirmed readings, but cannot write
        // new meter readings while issuing an invoice.
        'permissions': ['rooms', 'bills', 'maintenance'],
        'status': 'ACTIVE',
        'account_status': 'ACTIVE',
      });
      await seed('ManagerAssignments/$managerId/properties/$propertyId', {
        'owner_id': ownerId,
        'property_id': propertyId,
      });
      await seed('Services/$serviceId', {
        'owner_id': ownerId,
        'service_name': 'Internet',
        'description': '',
        'pricing_type': 'FIXED',
        'price': 175000,
        'unit': 'phòng/tháng',
        'service_status': 'ACTIVE',
        'scope_type': 'SELECTED_ROOMS',
        'property_ids': [],
        'room_ids': [roomId],
      });
      await seed('AppliedServices/$applicationId', {
        'service_id': serviceId,
        'property_id': propertyId,
        'room_id': roomId,
        'price': 175000,
        'effective_from': DateTime.utc(2026, 1),
        'effective_to': null,
      });
      for (final utility in [
        (
          type: 'ELECTRICITY',
          unit: 'kWh',
          rate: 3500,
          previous: 125,
          current: 200,
        ),
        (type: 'WATER', unit: 'm³', rate: 15000, previous: 10, current: 15),
      ]) {
        final readingId = '${roomId}_${currentKey}_${utility.type}';
        await seed('UtilityRates/manager-${utility.type}-$suffix', {
          'property_id': propertyId,
          'utility_type': utility.type,
          'unit': utility.unit,
          'unit_price': utility.rate,
          'effective_from': DateTime.utc(2020),
          'effective_to': null,
          'created_by': ownerId,
        });
        await seed('UtilityReadings/$readingId', {
          'room_id': roomId,
          'property_id': propertyId,
          'utility_type': utility.type,
          'unit': utility.unit,
          'billing_period': currentPeriod,
          'period_month': current.month.toString().padLeft(2, '0'),
          'period_year': current.year.toString(),
          'period_start': DateTime.utc(current.year, current.month),
          'previous_reading': utility.previous,
          'current_reading': utility.current,
          'reading_status': 'CONFIRMED',
          'recorded_at': DateTime.utc(2026, 1),
          'recorded_by': ownerId,
          'confirmed_at': DateTime.utc(2026, 1),
          'confirmed_by': ownerId,
          'note': 'Confirmed fixture',
        });
      }

      final authRepository = FirebaseAuthRepository(
        FirebaseAuthDataSource(auth),
        FirestoreAuthDataSource(firestore),
      );
      final authCubit = AuthCubit(
        signIn: SignInWithCredentials(authRepository),
        signOut: SignOut(authRepository),
        session: ManageAuthSession(authRepository),
      );
      await authCubit.start();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await authCubit.close();
      });
      final router = AppRouter(authCubit: authCubit);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ManagerAssignmentRepository>(
              create: (_) =>
                  FirestoreManagerAssignmentRepository(firestore, auth),
            ),
          ],
          child: MaterialApp(
            onGenerateRoute: router.onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pushNamed(
                      AppRoutes.managerBillCreate,
                      arguments: InvoiceCreationRouteArguments(
                        propertyId: propertyId,
                        roomId: roomId,
                      ),
                    ),
                    child: const Text('Open billing'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open billing'));
      for (var attempt = 0; attempt < 30; attempt++) {
        await tester.pump(const Duration(milliseconds: 300));
        if (find.text('Tiếp tục').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(
        find.text('Tenant Invoice'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .whereType<String>()
            .join(' | '),
      );
      expect(find.text('Tenant Invoice'), findsOneWidget);
      await tester.tap(find.text('Tiếp tục').last);
      for (var attempt = 0; attempt < 30; attempt++) {
        await tester.pump(const Duration(milliseconds: 300));
        if (find.text('Internet').evaluate().isNotEmpty ||
            find
                .textContaining('Không thể tải dữ liệu hóa đơn')
                .evaluate()
                .isNotEmpty) {
          break;
        }
      }
      if (find.text('Internet').evaluate().isEmpty &&
          find.text('Tiếp tục').evaluate().isNotEmpty) {
        await tester.tap(find.text('Tiếp tục').last);
        for (var attempt = 0; attempt < 30; attempt++) {
          await tester.pump(const Duration(milliseconds: 300));
          if (find.text('Internet').evaluate().isNotEmpty ||
              find
                  .textContaining('Không thể tải dữ liệu hóa đơn')
                  .evaluate()
                  .isNotEmpty) {
            break;
          }
        }
      }
      expect(
        find.text('Internet'),
        findsOneWidget,
        reason: find
            .byType(Text)
            .evaluate()
            .map((element) => (element.widget as Text).data)
            .whereType<String>()
            .join(' | '),
      );
      expect(
        find.textContaining('Không thể tải dữ liệu hóa đơn').evaluate().isEmpty,
        isTrue,
      );
      await tester.tap(find.text('Internet').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục').last);
      await tester.pumpAndSettle();
      expect(find.text('Tenant Invoice'), findsOneWidget);
      final issue = find.ancestor(
        of: find.text('Tạo hóa đơn'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      );
      await tester.tap(issue.last);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      final invoiceId =
          '${roomId}_${current.year}${current.month.toString().padLeft(2, '0')}';
      final invoice = await firestore
          .collection('Invoices')
          .doc(invoiceId)
          .get();
      expect(invoice.exists, isTrue);
      expect(invoice.data()?['owner_id'], ownerId);
      expect(invoice.data()?['created_by'], managerId);
      final details = await firestore
          .collection('InvoiceDetails')
          .where('invoice_id', isEqualTo: invoiceId)
          .get();
      expect(details.docs, hasLength(4));
      expect(
        details.docs.any(
          (doc) =>
              doc.data()['utility_type'] == 'ELECTRICITY' &&
              doc.data()['previous_reading'] == 125 &&
              doc.data()['current_reading'] == 200,
        ),
        isTrue,
      );
    },
  );
}
