import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_state.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/bill/domain/repositories/invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/owner_bill_list_page.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';

const authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Owner reads empty and populated invoices through AppRouter', (
    tester,
  ) async {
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

    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    const password = 'Owner-invoice-read-test-password-42!';
    final suffix = DateTime.now().microsecondsSinceEpoch.toString();
    final email = 'invoice-read-owner-$suffix@example.invalid';
    await auth.createUserWithEmailAndPassword(email: email, password: password);
    await auth.currentUser!.sendEmailVerification();
    final codesRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final codesResponse = await codesRequest.close();
    expect(codesResponse.statusCode, 200);
    final codes =
        (jsonDecode(await utf8.decodeStream(codesResponse))
                as Map<String, dynamic>)['oobCodes']
            as List<dynamic>;
    final code =
        codes.cast<Map<String, dynamic>>().lastWhere(
              (item) => item['email'] == email,
            )['oobCode']
            as String;
    await auth.applyActionCode(code);
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final uid = auth.currentUser!.uid;

    Map<String, Object?> string(String value) => {'stringValue': value};
    Map<String, Object?> integer(int value) => {
      'integerValue': value.toString(),
    };
    Map<String, Object?> timestamp(DateTime value) => {
      'timestampValue': value.toUtc().toIso8601String(),
    };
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

    final propertyId = 'invoice-read-home-$suffix';
    final roomId = 'invoice-read-room-$suffix';
    final tenantId = 'invoice-read-tenant-$suffix';
    final invoiceId = '${roomId}_202612';
    final periodStart = DateTime.utc(2026, 12, 1);
    final periodEnd = DateTime.utc(2026, 12, 31);
    final createdAt = DateTime.utc(2026, 12, 1);

    await seed('Users/$uid', {
      'user_id': string(uid),
      'firebase_uid': string(uid),
      'email': string(email),
      'full_name': string('Invoice Read Owner'),
      'phone_number': string(''),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$uid', {
      'user_document_id': string(uid),
      'user_id': string(uid),
    });
    await seed('Properties/$propertyId', {
      'owner_id': string(uid),
      'property_name': string('Invoice Read Home'),
      'address': string('Emulator'),
      'contact_info': {
        'mapValue': {'fields': <String, Object?>{}},
      },
      'note': string(''),
      'property_status': string('ACTIVE'),
      'floor_count': integer(2),
      'created_at': timestamp(createdAt),
      'updated_at': timestamp(createdAt),
    });
    await seed('Rooms/$roomId', {
      'property_id': string(propertyId),
      'room_number': string('READ-A01'),
      'floor': integer(1),
      'area': {'doubleValue': 25.0},
      'base_rent': integer(1000000),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(createdAt),
      'updated_at': timestamp(createdAt),
    });
    await seed('Tenants/$tenantId', {
      'tenant_id': string(tenantId),
      'owner_id': string(uid),
      'full_name': string('Invoice Read Tenant'),
      'phone_number': string('0901234567'),
      'email': string(''),
      'user_id': {'nullValue': null},
      'link_status': string('UNLINKED'),
    });

    final repository = FirestoreOwnerInvoiceRepository(
      firestore,
      auth,
      FirestoreRoomDataSource(firestore, auth),
    );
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
    expect(authCubit.state, isA<AuthAuthenticated>());
    expect(authCubit.currentUser?.role, UserRole.owner);
    addTearDown(authCubit.close);
    addTearDown(auth.signOut);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<OwnerBillRepository>.value(value: repository),
          RepositoryProvider<InvoiceCreationRepository>.value(
            value: repository,
          ),
        ],
        child: MaterialApp(
          onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pushNamed(AppRoutes.bills);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Danh sách hóa đơn'), findsOneWidget);
    expect(find.text('Chưa có hóa đơn.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await seed('Invoices/$invoiceId', {
      'invoice_id': string(invoiceId),
      'room_id': string(roomId),
      'contract_id': string('invoice-read-contract-$suffix'),
      'tenant_id': string(tenantId),
      'tenant_name': string('Invoice Read Tenant'),
      'billing_period': string('12/2026'),
      'period_start': timestamp(periodStart),
      'period_end': timestamp(periodEnd),
      'total_amount': integer(1000000),
      'created_by': string(uid),
      'created_at': timestamp(createdAt),
      'issued_at': timestamp(createdAt),
      'due_date': timestamp(DateTime.utc(2027, 1, 5)),
      'invoice_status': string('UNPAID'),
      'cancellation_reason': {'nullValue': null},
      'confirmed_by': {'nullValue': null},
    });
    await seed('InvoiceDetails/${invoiceId}_0', {
      'invoice_detail_id': string('${invoiceId}_0'),
      'invoice_id': string(invoiceId),
      'contract_id': string('invoice-read-contract-$suffix'),
      'tenant_id': string(tenantId),
      'billing_period': string('12/2026'),
      'fee_type': string('RENT'),
      'description': string('Tiền thuê phòng'),
      'quantity': integer(1),
      'unit_price': integer(1000000),
      'amount': integer(1000000),
      'service_id': {'nullValue': null},
      'applied_service_id': {'nullValue': null},
      'utility_reading_id': {'nullValue': null},
      'utility_rate_id': {'nullValue': null},
      'previous_reading': {'nullValue': null},
      'current_reading': {'nullValue': null},
      'unit': string('tháng'),
    });
    final listContext = tester.element(find.byType(OwnerBillListPage));
    await listContext.read<OwnerBillListCubit>().load();
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text(invoiceId.toUpperCase()), findsOneWidget);
    expect(find.text('Chưa có hóa đơn.'), findsNothing);

    await tester.tap(find.text(invoiceId.toUpperCase()));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    expect(find.text('Invoice Read Tenant'), findsOneWidget);
    expect(find.text('READ-A01 · Invoice Read Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
