import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/presentation/pages/tenant_bill_detail_page.dart';
import 'package:rentflow/features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import 'package:rentflow/features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/presentation/widgets/tenant_bill_widgets.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/notifications/domain/repositories/notification_repository.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_notifications_page.dart';

const _project = 'demo-rentflow';
const _password = 'Tenant-invoice-emulator-test-42!';
const _sharedTenantPassword = 'Cash-payment-tenant-password-42!';
const _sharedTenantUserDocumentId = 'shared-tenant-user-document';
const _authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9199,
);
const _firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8189,
);

Object _value(Object? value) {
  if (value == null) return {'nullValue': null};
  if (value is Timestamp) {
    return {'timestampValue': value.toDate().toUtc().toIso8601String()};
  }
  if (value is String) return {'stringValue': value};
  if (value is bool) return {'booleanValue': value};
  if (value is int) return {'integerValue': '$value'};
  if (value is double) return {'doubleValue': value};
  if (value is Iterable) {
    return {
      'arrayValue': {'values': value.map(_value).toList(growable: false)},
    };
  }
  if (value is DateTime) {
    return {'timestampValue': value.toUtc().toIso8601String()};
  }
  if (value is Map<String, Object?>) {
    return {
      'mapValue': {
        'fields': value.map((key, item) => MapEntry(key, _value(item))),
      },
    };
  }
  throw ArgumentError.value(value, 'value', 'Unsupported emulator value');
}

Future<void> _seed(
  String collection,
  String id,
  Map<String, Object?> data,
) async {
  final http = HttpClient();
  try {
    final request = await http.patchUrl(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/$collection/$id',
      ),
    );
    request.headers.set('Authorization', 'Bearer owner');
    request.headers.contentType = ContentType.json;
    request.write(
      jsonEncode({
        'fields': data.map((key, value) => MapEntry(key, _value(value))),
      }),
    );
    final response = await request.close();
    expect(response.statusCode, 200, reason: await utf8.decodeStream(response));
  } finally {
    http.close(force: true);
  }
}

Future<void> _verifyEmail(FirebaseAuth auth, String email) async {
  final http = HttpClient();
  try {
    final request = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$_authPort/emulator/v1/projects/$_project/oobCodes',
      ),
    );
    final response = await request.close();
    expect(response.statusCode, 200);
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final codes = (body['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final code = codes.lastWhere((item) => item['email'] == email)['oobCode'];
    await auth.applyActionCode(code as String);
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
  } finally {
    http.close(force: true);
  }
}

Future<({String invoiceId, String tenantEmail})> _sharedOwnerInvoice() async {
  final http = HttpClient();
  try {
    final request = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/$_project/databases/(default)/documents/TestFixtures/shared-owner-invoice',
      ),
    );
    request.headers.set('Authorization', 'Bearer owner');
    final response = await request.close();
    expect(response.statusCode, 200);
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final invoiceId =
        (body['fields'] as Map<String, dynamic>)['invoice_id']?['stringValue'];
    expect(invoiceId, isA<String>());
    final tenantEmail =
        (body['fields']
            as Map<String, dynamic>)['tenant_email']?['stringValue'];
    expect(tenantEmail, isA<String>());
    return (invoiceId: invoiceId as String, tenantEmail: tenantEmail as String);
  } finally {
    http.close(force: true);
  }
}

Future<String> _createTenantAccount(FirebaseAuth auth, String suffix) async {
  final email = 'tenant-invoice-$suffix@example.invalid';
  await auth.createUserWithEmailAndPassword(email: email, password: _password);
  await auth.currentUser!.sendEmailVerification();
  await _verifyEmail(auth, email);
  final uid = auth.currentUser!.uid;
  final userDocumentId = 'tenant-account-$suffix';
  final userId = 'tenant-user-key-$suffix';
  await _seed('AuthUidMappings', uid, {
    'user_document_id': userDocumentId,
    'user_id': userId,
  });
  await _seed('Users', userDocumentId, {
    'user_id': userId,
    'firebase_uid': uid,
    'email': email,
    'full_name': 'Tenant Invoice $suffix',
    'phone_number': '0901234567',
    'role': 'TENANT',
    'account_status': 'ACTIVE',
  });
  return userDocumentId;
}

Future<AuthCubit> _authCubit(FirebaseAuth auth, FirebaseFirestore db) async {
  final repository = FirebaseAuthRepository(
    FirebaseAuthDataSource(auth),
    FirestoreAuthDataSource(db),
  );
  final cubit = AuthCubit(
    signIn: SignInWithCredentials(repository),
    signOut: SignOut(repository),
    session: ManageAuthSession(repository),
  );
  await cubit.start();
  expect(cubit.currentUser, isNotNull);
  return cubit;
}

Future<NavigatorState> _mountBills(
  WidgetTester tester,
  AuthCubit authCubit,
  TenantBillRepository repository,
  NotificationRepository notifications,
) async {
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<TenantBillRepository>.value(value: repository),
        RepositoryProvider<NotificationRepository>.value(value: notifications),
      ],
      child: BlocProvider<AuthCubit>.value(
        value: authCubit,
        child: MaterialApp(
          onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    ),
  );
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  navigator.pushNamed(AppRoutes.tenantBills);
  await tester.pump();
  return navigator;
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

Future<void> _seedInvoice({
  required String invoiceId,
  required String profileId,
  required String? userDocumentId,
  required String ownerId,
  required String roomId,
  required String propertyId,
  required String propertyName,
  required String roomCode,
  required String contractId,
  required String period,
  required DateTime periodStart,
  required int rentAmount,
  required int utilityAmount,
  required String utilityName,
  required String status,
}) async {
  final total = rentAmount + utilityAmount;
  final due = DateTime.utc(periodStart.year, periodStart.month + 1, 5);
  await _seed('InvoiceDetails', '${invoiceId}_0', {
    'invoice_detail_id': '${invoiceId}_0',
    'invoice_id': invoiceId,
    'contract_id': contractId,
    'tenant_id': profileId,
    'tenant_user_id': userDocumentId,
    'owner_id': ownerId,
    'property_id': propertyId,
    'billing_period': period,
    'fee_type': 'RENT',
    'description': 'Tiền thuê phòng',
    'quantity': 1,
    'unit_price': rentAmount,
    'amount': rentAmount,
    'unit': 'tháng',
  });
  await _seed('InvoiceDetails', '${invoiceId}_1', {
    'invoice_detail_id': '${invoiceId}_1',
    'invoice_id': invoiceId,
    'contract_id': contractId,
    'tenant_id': profileId,
    'tenant_user_id': userDocumentId,
    'owner_id': ownerId,
    'property_id': propertyId,
    'billing_period': period,
    'fee_type': 'WATER',
    'description': utilityName,
    'quantity': 1,
    'unit_price': utilityAmount,
    'amount': utilityAmount,
    'previous_reading': 18,
    'current_reading': 19,
    'unit': 'm³',
  });
  await _seed('Invoices', invoiceId, {
    'invoice_id': invoiceId,
    'room_id': roomId,
    'contract_id': contractId,
    'tenant_id': profileId,
    'tenant_user_id': userDocumentId,
    'owner_id': ownerId,
    'property_id': propertyId,
    'property_name': propertyName,
    'room_code': roomCode,
    'billing_period': period,
    'period_start': periodStart,
    'period_end': DateTime.utc(periodStart.year, periodStart.month + 1, 0),
    'total_amount': total,
    'detail_count': 2,
    'detail_ids': ['${invoiceId}_0', '${invoiceId}_1'],
    'created_by': ownerId,
    'created_at': periodStart,
    'due_date': due,
    'invoice_status': status,
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'unlinked Tenant sees empty state and sign-out ends invoice watch',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.app.options.projectId, _project);
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      await auth.signOut();
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final userDocumentId = await _createTenantAccount(auth, suffix);
      final authCubit = await _authCubit(auth, db);
      addTearDown(authCubit.close);
      addTearDown(auth.signOut);

      final navigator = await _mountBills(
        tester,
        authCubit,
        FirestoreTenantBillRepository(db, auth),
        FirestoreNotificationRepository(db, auth),
      );
      await _pumpUntil(tester, find.text('Chưa có hóa đơn nào.'));
      expect(authCubit.currentUser!.id, userDocumentId);
      await auth.signOut();
      await _pumpUntil(tester, find.text('Không thể tải danh sách hóa đơn.'));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invoice remains readable when legacy Rules deny payment history',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      await auth.signOut();
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final userDocumentId = await _createTenantAccount(auth, suffix);
      final ownerId = 'payment-history-owner-$suffix';
      final tenantId = 'payment-history-tenant-$suffix';
      final propertyId = 'payment-history-property-$suffix';
      final roomId = 'payment-history-room-$suffix';
      final contractId = 'payment-history-contract-$suffix';
      final invoiceId = 'payment-history-invoice-$suffix';
      await _seed('Tenants', tenantId, {
        'tenant_id': tenantId,
        'owner_id': ownerId,
        'user_id': userDocumentId,
        'link_status': 'LINKED',
        'created_for_contract_id': contractId,
      });
      await _seed('Contracts', contractId, {
        'owner_id': ownerId,
        'property_id': propertyId,
        'room_id': roomId,
        'tenant_id': tenantId,
        'representative_tenant_id': tenantId,
        'contract_status': 'ACTIVE',
      });
      await _seedInvoice(
        invoiceId: invoiceId,
        profileId: tenantId,
        userDocumentId: userDocumentId,
        ownerId: ownerId,
        roomId: roomId,
        propertyId: propertyId,
        propertyName: 'Nhà trọ kiểm thử',
        roomCode: 'A-101',
        contractId: contractId,
        period: '12/2026',
        periodStart: DateTime.utc(2026, 12),
        rentAmount: 1000000,
        utilityAmount: 50000,
        utilityName: 'Nước sinh hoạt',
        status: 'UNPAID',
      );

      final invoices = await FirestoreTenantBillRepository(
        db,
        auth,
      ).getInvoices(userDocumentId);

      expect(invoices, hasLength(1));
      expect(invoices.single.total, 1050000);
      expect(invoices.single.paymentHistoryAvailable, isFalse);
      await auth.signOut();
    },
    // This is legacy-only: the current Hybrid candidate intentionally lets a
    // linked Tenant read their own payment history, so this case would assert
    // the wrong policy under that candidate.
    skip: !const bool.fromEnvironment('LEGACY_PAYMENT_RULES'),
  );

  testWidgets(
    'Tenant linked after invoice issuance can open historical invoice from an unlinked profile',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      await auth.signOut();
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final userDocumentId = await _createTenantAccount(auth, suffix);
      final ownerId = 'late-link-owner-$suffix';
      final tenantId = 'late-link-profile-$suffix';
      final propertyId = 'late-link-property-$suffix';
      final roomId = 'late-link-room-$suffix';
      final contractId = 'late-link-contract-$suffix';
      final invoiceId = 'late-link-invoice-$suffix';
      await _seed('Tenants', tenantId, {
        'tenant_id': tenantId,
        'owner_id': ownerId,
        'user_id': userDocumentId,
        'link_status': 'LINKED',
        'created_for_contract_id': contractId,
      });
      await _seed('Contracts', contractId, {
        'owner_id': ownerId,
        'property_id': propertyId,
        'room_id': roomId,
        'tenant_id': tenantId,
        'representative_tenant_id': tenantId,
        'contract_status': 'ENDED',
      });
      await _seedInvoice(
        invoiceId: invoiceId,
        profileId: tenantId,
        userDocumentId: null,
        ownerId: ownerId,
        roomId: roomId,
        propertyId: propertyId,
        propertyName: 'Nhà trọ lịch sử',
        roomCode: 'A-101',
        contractId: contractId,
        period: '12/2026',
        periodStart: DateTime.utc(2026, 12, 1),
        rentAmount: 1258064,
        utilityAmount: 0,
        utilityName: 'Không phát sinh',
        status: 'PAID',
      );

      final repository = FirestoreTenantBillRepository(db, auth);
      final invoices = await repository.getInvoices(userDocumentId);
      expect(invoices, hasLength(1));
      expect(invoices.single.id, invoiceId);
      expect(invoices.single.total, 1258064);

      final authCubit = await _authCubit(auth, db);
      addTearDown(authCubit.close);
      addTearDown(auth.signOut);
      final navigator = await _mountBills(
        tester,
        authCubit,
        repository,
        FirestoreNotificationRepository(db, auth),
      );
      await _pumpUntil(tester, find.textContaining('1.258.064'));
      final tile = find.byWidgetPredicate(
        (widget) => widget is TenantBillTile && widget.invoice.id == invoiceId,
      );
      expect(tile, findsOneWidget);
      await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
      expect(find.text('1.258.064 đ'), findsWidgets);
      expect(tester.takeException(), isNull);
      navigator.pop();
    },
  );

  testWidgets(
    'linked Tenant receives live invoices from multiple Owners through AppRouter',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.app.options.projectId, _project);
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      await auth.signOut();
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final userDocumentId = await _createTenantAccount(auth, suffix);
      final profileA = 'tenant-profile-a-$suffix';
      final profileB = 'tenant-profile-b-$suffix';
      final legacyProfileId = auth.currentUser!.uid;
      final ownerA = 'owner-a-$suffix';
      final ownerB = 'owner-b-$suffix';
      final propertyA = 'property-a-$suffix';
      final propertyB = 'property-b-$suffix';
      final roomA = 'room-a-$suffix';
      final roomB = 'room-b-$suffix';
      final contractA = 'contract-a-$suffix';
      final contractB = 'contract-b-$suffix';
      final profileIds = [profileA, profileB, legacyProfileId];
      for (var index = 0; index < profileIds.length; index++) {
        final id = profileIds[index];
        final isLegacy = id == legacyProfileId;
        await _seed('Tenants', id, {
          'tenant_id': id,
          'owner_id': index == 1 ? ownerB : ownerA,
          'user_id': userDocumentId,
          'link_status': 'LINKED',
          'full_name': 'Tenant ${index + 1}',
          'phone_number': '0901234567',
          'email': '',
          'created_for_contract_id': isLegacy
              ? 'legacy-contract-$suffix'
              : 'contract-${index == 0 ? 'a' : 'b'}-$suffix',
        });
      }
      await _seed('Tenants', 'unlinked-$suffix', {
        'tenant_id': 'unlinked-$suffix',
        'owner_id': ownerA,
        'user_id': null,
        'link_status': 'UNLINKED',
        'full_name': 'Unlinked tenant',
      });
      await _seed('Contracts', contractA, {
        'owner_id': ownerA,
        'property_id': propertyA,
        'room_id': roomA,
        'tenant_id': profileA,
        'representative_tenant_id': profileA,
        'contract_status': 'ACTIVE',
      });
      await _seed('Contracts', contractB, {
        'owner_id': ownerB,
        'property_id': propertyB,
        'room_id': roomB,
        'tenant_id': profileB,
        'representative_tenant_id': profileB,
        'contract_status': 'ACTIVE',
      });
      await _seed('Contracts', 'legacy-contract-$suffix', {
        'owner_id': ownerA,
        'property_id': propertyA,
        'room_id': 'legacy-room-$suffix',
        'tenant_id': legacyProfileId,
        'representative_tenant_id': legacyProfileId,
        'contract_status': 'ACTIVE',
      });
      final legacyId = 'legacy-invoice-$suffix';
      await _seed('InvoiceDetails', '${legacyId}_0', {
        'invoice_detail_id': '${legacyId}_0',
        'invoice_id': legacyId,
        'contract_id': 'legacy-contract-$suffix',
        'tenant_id': legacyProfileId,
        'tenant_user_id': userDocumentId,
        'owner_id': ownerA,
        'billing_period': '12/2026',
        'fee_type': 'RENT',
        'description': 'Legacy amount must not appear',
        'quantity': 1,
        'unit_price': 9999999,
        'amount': 9999999,
      });
      await _seed('Invoices', legacyId, {
        'invoice_id': legacyId,
        'room_id': 'legacy-room-$suffix',
        'contract_id': 'legacy-contract-$suffix',
        'tenant_id': legacyProfileId,
        'tenant_user_id': userDocumentId,
        'owner_id': ownerA,
        'billing_period': '12/2026',
        'period_start': DateTime.utc(2026, 12, 1),
        'created_at': DateTime.utc(2026, 12, 1),
        'due_date': DateTime.utc(2027, 1, 5),
        'total_amount': 9999999,
        'invoice_status': 'UNPAID',
      });
      final oldSnapshotInvoice = 'old-snapshot-invoice-$suffix';
      await _seed('Invoices', oldSnapshotInvoice, {
        'invoice_id': oldSnapshotInvoice,
        'room_id': roomA,
        'contract_id': contractA,
        'tenant_id': profileA,
        'billing_period': '11/2026',
        'period_start': DateTime.utc(2026, 11, 1),
        'created_at': DateTime.utc(2026, 11, 1),
        'due_date': DateTime.utc(2026, 12, 5),
        'total_amount': 7777777,
        'invoice_status': 'UNPAID',
      });

      final authCubit = await _authCubit(auth, db);
      addTearDown(authCubit.close);
      addTearDown(auth.signOut);
      final navigator = await _mountBills(
        tester,
        authCubit,
        FirestoreTenantBillRepository(db, auth),
        FirestoreNotificationRepository(db, auth),
      );
      await _pumpUntil(tester, find.text('Chưa có hóa đơn nào.'));

      final invoiceA = 'invoice-a-$suffix';
      final invoiceB = 'invoice-b-$suffix';
      await _seedInvoice(
        invoiceId: invoiceA,
        profileId: profileA,
        userDocumentId: userDocumentId,
        ownerId: ownerA,
        roomId: roomA,
        propertyId: propertyA,
        propertyName: 'Nhà trọ của Owner A',
        roomCode: 'A-101',
        contractId: contractA,
        period: '12/2026',
        periodStart: DateTime.utc(2026, 12, 1),
        rentAmount: 1000000,
        utilityAmount: 50000,
        utilityName: 'Nước sinh hoạt',
        status: 'UNPAID',
      );
      await _seedInvoice(
        invoiceId: invoiceB,
        profileId: profileB,
        userDocumentId: userDocumentId,
        ownerId: ownerB,
        roomId: roomB,
        propertyId: propertyB,
        propertyName: 'Nhà trọ của Owner B',
        roomCode: 'B-202',
        contractId: contractB,
        period: '01/2027',
        periodStart: DateTime.utc(2027, 1, 1),
        rentAmount: 400000,
        utilityAmount: 60000,
        utilityName: 'Nước sinh hoạt',
        status: 'PAID',
      );
      final repository = FirestoreTenantBillRepository(db, auth);
      final loadedInvoices = await repository.getInvoices(userDocumentId);
      expect(loadedInvoices, hasLength(2));
      final streamedInvoices = await repository
          .watchInvoices(userDocumentId)
          .firstWhere((invoices) => invoices.length == 2)
          .timeout(const Duration(seconds: 10));
      expect(streamedInvoices, hasLength(2));
      final notificationId = 'invoice-notice-$suffix';
      await _seed('Notifications', notificationId, {
        'notification_id': notificationId,
        'notification_type': 'INVOICE_ISSUED',
        'recipient_user_id': userDocumentId,
        'recipient_role': 'TENANT',
        'owner_id': ownerA,
        'tenant_id': profileA,
        'invoice_id': invoiceA,
        'billing_period': '12/2026',
        'title': 'Hóa đơn mới',
        'body': 'Hóa đơn kỳ 12/2026 đã được phát hành.',
        'is_read': false,
        'read_at': null,
        'created_at': DateTime.utc(2026, 12, 1),
      });
      await _pumpUntil(tester, find.text('Hóa đơn tháng 12/2026'));
      await _pumpUntil(tester, find.text('Hóa đơn tháng 01/2027'));
      expect(find.text('1.050.000 đ'), findsOneWidget);
      expect(find.text('460.000 đ'), findsOneWidget);
      expect(find.text('9.999.999 đ'), findsNothing);
      expect(find.text('7.777.777 đ'), findsNothing);
      expect(find.text('Tất cả (2)'), findsOneWidget);
      expect(find.text('Đã thanh toán (1)'), findsOneWidget);
      expect(find.text('Chưa thanh toán (1)'), findsOneWidget);

      final notificationQuery = await db
          .collection('Notifications')
          .where('recipient_user_id', isEqualTo: userDocumentId)
          .get(const GetOptions(source: Source.server));
      expect(notificationQuery.docs, hasLength(1));
      final unreadCount = await FirestoreNotificationRepository(
        db,
        auth,
      ).watchUnreadCount().first.timeout(const Duration(seconds: 15));
      expect(unreadCount, 1);
      navigator.push(
        CupertinoPageRoute<void>(
          builder: (_) => const TenantNotificationsPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hóa đơn mới'), findsOneWidget);
      await tester.tap(find.text('Hóa đơn mới'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
      expect(find.textContaining('Mã HD:'), findsNothing);
      expect(
        (await db.collection('Notifications').doc(notificationId).get())
            .data()?['is_read'],
        true,
      );
      expect(
        await FirestoreNotificationRepository(
          db,
          auth,
        ).watchUnreadCount().first.timeout(const Duration(seconds: 15)),
        0,
      );
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      final oldInvoice =
          (await db
                  .collection('Invoices')
                  .doc(invoiceA)
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      await _seed('Invoices', invoiceA, {
        ...oldInvoice,
        'created_at': DateTime.utc(2026, 12, 2),
      });
      navigator.pushNamed(
        AppRoutes.tenantBillDetail,
        arguments: TenantBillNotificationTarget(
          invoiceId: invoiceA,
          issuedAt: DateTime.utc(2026, 12, 1),
        ),
      );
      await _pumpUntil(
        tester,
        find.text('Hóa đơn này đã bị xóa hoặc được phát hành lại.'),
      );
      expect(
        find.text('Hóa đơn này đã bị xóa hoặc được phát hành lại.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hóa đơn tháng 12/2026'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
      expect(find.textContaining('Mã HD:'), findsNothing);
      expect(find.text('A-101'), findsOneWidget);
      expect(find.text('Nhà trọ của Owner A'), findsOneWidget);
      expect(find.text('Nước sinh hoạt'), findsOneWidget);
      expect(find.text('1.050.000 đ'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Đã thanh toán (1)'));
      await tester.pump();
      expect(find.text('Hóa đơn tháng 01/2027'), findsOneWidget);
      expect(find.text('Hóa đơn tháng 12/2026'), findsNothing);
      await tester.tap(find.text('Tất cả (2)'));
      await tester.pump();
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 360),
      );
      await tester.pumpAndSettle();

      final invoiceC = 'invoice-c-$suffix';
      await _seedInvoice(
        invoiceId: invoiceC,
        profileId: profileA,
        userDocumentId: userDocumentId,
        ownerId: ownerA,
        roomId: roomA,
        propertyId: propertyA,
        propertyName: 'Nhà trọ của Owner A',
        roomCode: 'A-101',
        contractId: contractA,
        period: '02/2027',
        periodStart: DateTime.utc(2027, 2, 1),
        rentAmount: 1000000,
        utilityAmount: 0,
        utilityName: 'Nước sinh hoạt',
        status: 'UNPAID',
      );
      await _pumpUntil(tester, find.text('Hóa đơn tháng 02/2027'));
      expect(find.text('Tất cả (3)'), findsOneWidget);

      await auth.signOut();
      await _pumpUntil(tester, find.text('Không thể tải danh sách hóa đơn.'));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tenant Simulator reads the exact invoice issued by the Owner Simulator',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      await FirebaseEnvironment.initialize();
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      final sharedFixture = await _sharedOwnerInvoice();
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: sharedFixture.tenantEmail,
        password: _sharedTenantPassword,
      );
      final authCubit = await _authCubit(auth, db);
      addTearDown(authCubit.close);
      addTearDown(auth.signOut);

      final bills = FirestoreTenantBillRepository(db, auth);
      final tenantInvoices = await bills.getInvoices(
        _sharedTenantUserDocumentId,
      );
      // The Owner integration seeds three linked business profiles for this
      // account while exercising cross-profile authorization. Assert against
      // the specific invoice issued by its AppRouter flow.
      expect(tenantInvoices.length, greaterThanOrEqualTo(3));
      final sharedInvoiceId = sharedFixture.invoiceId;
      final issuedInvoices = tenantInvoices
          .where((candidate) => candidate.id == sharedInvoiceId)
          .toList();
      expect(issuedInvoices, hasLength(1));
      final invoice = issuedInvoices.single;
      expect(invoice.total, 1356567);
      expect(invoice.lines, hasLength(4));
      expect(
        invoice.lines.map((line) => line.kind),
        containsAll([
          TenantBillLineKind.rent,
          TenantBillLineKind.electricity,
          TenantBillLineKind.water,
          TenantBillLineKind.service,
        ]),
      );

      final notices = await FirestoreNotificationRepository(
        db,
        auth,
      ).watchNotifications().first.timeout(const Duration(seconds: 10));
      expect(notices.map((notice) => notice.invoiceId), contains(invoice.id));

      final navigator = await _mountBills(
        tester,
        authCubit,
        bills,
        FirestoreNotificationRepository(db, auth),
      );
      await _pumpUntil(tester, find.textContaining('1.356.567'));
      final invoiceTile = find.byWidgetPredicate(
        (widget) => widget is TenantBillTile && widget.invoice.id == invoice.id,
      );
      expect(invoiceTile, findsOneWidget);
      // The invoice list extends behind its transparent AppBar. Center the
      // tile in the viewport so the hit target is not covered by that bar.
      await Scrollable.ensureVisible(
        tester.element(invoiceTile),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(invoiceTile);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
      expect(find.textContaining('Theo kWh'), findsOneWidget);
      expect(find.textContaining('Theo m³'), findsOneWidget);
      expect(find.text('Tổng thanh toán'), findsOneWidget);
      expect(tester.takeException(), isNull);
      navigator.pop();
    },
    // Run only after the Owner Simulator has issued this shared invoice into
    // the same persistent Emulator.
    skip: !const bool.fromEnvironment('BILLING_SHARED_INVOICE'),
  );
}
