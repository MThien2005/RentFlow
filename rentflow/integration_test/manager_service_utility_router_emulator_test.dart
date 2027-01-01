import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/router/manager_router.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/core/auth/operation_context.dart';
import 'package:rentflow/features/assignment/data/repositories/firestore_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/assignment/domain/repositories/manager_assignment_repository.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/manager/bill/data/manager_invoice_creation_repository.dart';
import 'package:rentflow/features/bill/presentation/bloc/owner_bill_list_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/owner_bill_list_page.dart';
import 'package:rentflow/features/bill/domain/usecases/owner_bill_usecases.dart';
import 'package:rentflow/features/notifications/domain/repositories/notification_repository.dart';
import 'package:rentflow/features/notifications/domain/entities/in_app_notification.dart';
import 'package:rentflow/features/tenant/link/data/firestore_tenant_link_repository.dart';
import 'package:rentflow/features/tenant/link/domain/tenant_link_repository.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/contract/data/repositories/firestore_owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/presentation/bloc/tenant_bill_cubit.dart';
import 'package:rentflow/features/tenant/bill/presentation/pages/tenant_bill_list_page.dart';
import 'package:rentflow/features/tenant/bill/domain/usecases/get_tenant_invoices.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/presentation/widgets/room_ui.dart'
    show formatVnd;
import 'package:rentflow/features/service/presentation/bloc/service_cubit.dart';
import 'package:rentflow/features/service/presentation/pages/service_scope_page.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';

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

  testWidgets('Manager records utility readings through ManagerRouter', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    final http = HttpClient();
    addTearDown(() => http.close(force: true));

    final suffix = DateTime.now().microsecondsSinceEpoch.toString();
    final email = 'manager-ops-$suffix@example.invalid';
    const password = 'Manager-operations-emulator-42!';
    await auth.createUserWithEmailAndPassword(email: email, password: password);
    await auth.currentUser!.sendEmailVerification();
    final codeRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final codeResponse = await codeRequest.close();
    final codePayload =
        jsonDecode(await utf8.decodeStream(codeResponse))
            as Map<String, dynamic>;
    final code =
        (codePayload['oobCodes'] as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .lastWhere((item) => item['email'] == email)['oobCode']
            as String;
    await auth.applyActionCode(code);
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final uid = auth.currentUser!.uid;
    Future<String> createVerifiedAccount(String accountEmail) async {
      await auth.signOut();
      await auth.createUserWithEmailAndPassword(
        email: accountEmail,
        password: password,
      );
      await auth.currentUser!.sendEmailVerification();
      final request = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final response = await request.close();
      final payload =
          jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
      final code =
          (payload['oobCodes'] as List<dynamic>)
                  .cast<Map<String, dynamic>>()
                  .lastWhere((item) => item['email'] == accountEmail)['oobCode']
              as String;
      await auth.applyActionCode(code);
      await auth.currentUser!.reload();
      await auth.currentUser!.getIdToken(true);
      return auth.currentUser!.uid;
    }

    final ownerEmail = 'owner-invoice-$suffix@example.invalid';
    final ownerId = await createVerifiedAccount(ownerEmail);
    final tenantEmail = 'tenant-invoice-$suffix@example.invalid';
    final tenantUid = await createVerifiedAccount(tenantEmail);
    await auth.signOut();
    await auth.signInWithEmailAndPassword(email: email, password: password);
    final managerUid = uid;
    final propertyId = 'manager-property-$suffix';
    final roomId = 'manager-room-$suffix';

    Map<String, Object?> value(Object? input) {
      if (input == null) return {'nullValue': null};
      if (input is String) return {'stringValue': input};
      if (input is bool) return {'booleanValue': input};
      if (input is int) return {'integerValue': '$input'};
      if (input is DateTime) {
        return {'timestampValue': input.toUtc().toIso8601String()};
      }
      if (input is List) {
        return {
          'arrayValue': {'values': input.map(value).toList()},
        };
      }
      throw ArgumentError.value(input);
    }

    Future<void> seed(String path, Map<String, Object?> data) async {
      final request = await http.patchUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'fields': data.map((key, item) => MapEntry(key, value(item))),
        }),
      );
      final response = await request.close();
      expect(
        response.statusCode,
        200,
        reason: await utf8.decodeStream(response),
      );
    }

    await seed('Users/$ownerId', {
      'user_id': ownerId,
      'firebase_uid': ownerId,
      'email': ownerEmail,
      'full_name': 'Owner',
      'role': 'OWNER',
      'account_status': 'ACTIVE',
    });
    await seed('Users/$uid', {
      'user_id': uid,
      'firebase_uid': uid,
      'email': email,
      'full_name': 'Utility Manager',
      'role': 'MANAGER',
      'account_status': 'ACTIVE',
    });
    await seed('Users/$tenantUid', {
      'user_id': tenantUid,
      'firebase_uid': tenantUid,
      'email': tenantEmail,
      'full_name': 'Invoice Tenant',
      'phone_number': '0900000000',
      'role': 'TENANT',
      'account_status': 'ACTIVE',
    });
    await seed('AuthUidMappings/$uid', {
      'user_id': uid,
      'user_document_id': uid,
    });
    await seed('AuthUidMappings/$ownerId', {
      'user_id': ownerId,
      'user_document_id': ownerId,
    });
    await seed('AuthUidMappings/$tenantUid', {
      'user_id': tenantUid,
      'user_document_id': tenantUid,
    });
    await seed('Properties/$propertyId', {
      'owner_id': ownerId,
      'property_name': 'Assigned Test House',
      'address': 'Emulator',
      'property_status': 'ACTIVE',
    });
    await seed('Rooms/$roomId', {
      'property_id': propertyId,
      'room_number': 'R01',
      'area': 25,
      'base_rent': 1000000,
      'room_status': 'AVAILABLE',
      'note': '',
    });
    final tenantId = 'manager-tenant-$suffix';
    final contractId = 'manager-contract-$suffix';
    await seed('Tenants/$tenantId', {
      'tenant_id': tenantId,
      'owner_id': ownerId,
      'created_for_contract_id': contractId,
      'full_name': 'Invoice Tenant',
      'phone_number': '0900000000',
      'email': '',
      'user_id': tenantUid,
      'link_status': 'LINKED',
    });
    await seed('Contracts/$contractId', {
      'owner_id': ownerId,
      'property_id': propertyId,
      'room_id': roomId,
      'tenant_id': tenantId,
      'representative_tenant_id': tenantId,
      'contract_status': 'ACTIVE',
      'start_date': DateTime.utc(2020),
      'move_in_date': DateTime.utc(2020),
      'end_date': DateTime.utc(2035),
      'move_out_date': null,
      'monthly_rent': 1000000,
      'occupant_count': 1,
      'deposit_amount': 0,
      'note': '',
      'created_by': ownerId,
      'signed_at': DateTime.utc(2020),
      'created_at': DateTime.utc(2020),
      'updated_at': DateTime.utc(2020),
    });
    await seed('ManagerAssignments/$uid', {
      'owner_id': ownerId,
      'firebase_uid': uid,
      'user_id': uid,
      'email': email,
      'full_name': 'Utility Manager',
      'phone_number': '',
      'property_ids': [propertyId],
      'permissions': [
        'rooms',
        'services',
        'utilityReadings',
        'bills',
        'contracts',
      ],
      'status': 'ACTIVE',
      'account_status': 'ACTIVE',
    });
    await seed('ManagerAssignments/$uid/properties/$propertyId', {
      'owner_id': ownerId,
      'property_id': propertyId,
    });

    // Seed a prior confirmed meter period so the Manager's form can adjust
    // the previous value. The update creates an audit document atomically;
    // it must not need client read access to the absent audit document first.
    final selectedPeriod = DateTime.now();
    final currentMonth = selectedPeriod.month.toString().padLeft(2, '0');
    final previousPeriod = DateTime.utc(
      selectedPeriod.year,
      selectedPeriod.month - 1,
    );
    final previousMonth = previousPeriod.month.toString().padLeft(2, '0');
    final previousYear = previousPeriod.year.toString();
    const idSeparator = '_';
    for (final meter in [
      (type: 'ELECTRICITY', unit: 'kWh', old: 80, current: 90),
      (type: 'WATER', unit: 'm³', old: 16, current: 18),
    ]) {
      final previousId =
          '$roomId$idSeparator$previousYear$previousMonth$idSeparator${meter.type}';
      await seed('UtilityReadings/$previousId', {
        'room_id': roomId,
        'property_id': propertyId,
        'utility_type': meter.type,
        'unit': meter.unit,
        'billing_period': '$previousMonth/$previousYear',
        'period_month': previousMonth,
        'period_year': previousYear,
        'period_start': previousPeriod,
        'previous_reading': meter.old,
        'current_reading': meter.current,
        'previous_reading_id': null,
        'reading_status': 'CONFIRMED',
        'recorded_at': previousPeriod,
        'recorded_by': ownerId,
        'confirmed_at': previousPeriod,
        'confirmed_by': ownerId,
        'note': 'Prior confirmed reading',
      });
      await seed('UtilityReadingLocks/${roomId}_${meter.type}', {
        'owner_id': ownerId,
        'property_id': propertyId,
        'room_id': roomId,
        'utility_type': meter.type,
        'current_reading_id': previousId,
        'updated_at': previousPeriod,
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
    expect(authCubit.currentUser?.role.name, 'manager');
    final assignmentRepository = FirestoreManagerAssignmentRepository(
      firestore,
      auth,
    );
    final managerAssignment = ManagerAssignment(
      id: uid,
      ownerId: ownerId,
      fullName: 'Utility Manager',
      email: email,
      phone: '',
      propertyId: propertyId,
      propertyIds: {propertyId},
      permissions: {
        ManagerPermission.rooms,
        ManagerPermission.services,
        ManagerPermission.utilityReadings,
        ManagerPermission.bills,
        ManagerPermission.contracts,
      },
      status: ManagerStatus.active,
      createdAt: DateTime.now(),
    );
    final managerOperationContext = OperationContext.manager(
      actorUid: uid,
      assignment: managerAssignment,
    );
    final priorElectricityId =
        '$roomId$idSeparator$previousYear$previousMonth${idSeparator}ELECTRICITY';
    final priorElectricityLock = await firestore
        .collection('UtilityReadingLocks')
        .doc('${roomId}_ELECTRICITY')
        .get(const GetOptions(source: Source.server));
    expect(priorElectricityLock.exists, isTrue);
    expect(
      priorElectricityLock.data()?['current_reading_id'],
      priorElectricityId,
    );
    final ownerBillRepository = FirestoreOwnerInvoiceRepository(
      firestore,
      auth,
      FirestoreRoomDataSource(
        firestore,
        auth,
        operationContext: managerOperationContext,
      ),
      operationContext: managerOperationContext,
    );
    final ownerContractRepository = FirestoreOwnerContractRepository(
      firestore,
      auth,
      FirestoreRoomDataSource(firestore, auth),
    );
    final router = ManagerRouter(authCubit);
    var managerAuthClosed = false;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      if (!managerAuthClosed) await authCubit.close();
    });

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ManagerAssignmentRepository>(
            create: (_) => assignmentRepository,
          ),
          RepositoryProvider<NotificationRepository>(
            create: (_) => FirestoreNotificationRepository(firestore, auth),
          ),
          RepositoryProvider<OwnerBillRepository>.value(
            value: ownerBillRepository,
          ),
          RepositoryProvider<OwnerContractRepository>.value(
            value: ownerContractRepository,
          ),
          RepositoryProvider<TenantLinkRepository>(
            create: (_) => FirestoreTenantLinkRepository(firestore, auth),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          initialRoute: AppRoutes.managerServices,
          onGenerateRoute: router.generate,
        ),
      ),
    );
    await tester.pump();
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.byTooltip('Tạo dịch vụ').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byTooltip('Tạo dịch vụ'));
    await tester.pumpAndSettle();
    final serviceFields = find.byType(TextFormField);
    expect(serviceFields, findsNWidgets(3));
    await tester.enterText(serviceFields.at(0), 'Dịch vụ Manager');
    await tester.enterText(serviceFields.at(1), '125000');
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Assigned Test House').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(
      find.text('Assigned Test House'),
      findsOneWidget,
      reason:
          '${find.byType(Text).evaluate().map((element) => (element.widget as Text).data).join(' | ')} | service state: ${BlocProvider.of<ServiceCubit>(tester.element(find.byType(ServiceScopePage))).state.errorMessage}',
    );
    await tester.tap(find.text('Assigned Test House'));
    await tester.tap(find.text('Tiếp tục').last);
    for (var attempt = 0; attempt < 24; attempt++) {
      if (find.text('Dịch vụ Manager').evaluate().isNotEmpty ||
          find.textContaining('Chưa thể tạo dịch vụ:').evaluate().isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(
      find.text('Dịch vụ Manager'),
      findsWidgets,
      reason: find.textContaining('Chưa thể tạo dịch vụ:').evaluate().isEmpty
          ? 'Manager service creation did not return to the catalogue.'
          : tester
                .widget<Text>(
                  find.textContaining('Chưa thể tạo dịch vụ:').first,
                )
                .data,
    );
    final managerApplications = await firestore
        .collection('AppliedServices')
        .where('property_id', isEqualTo: propertyId)
        .where('owner_id', isEqualTo: ownerId)
        .get(const GetOptions(source: Source.server));
    expect(managerApplications.docs, hasLength(1));
    final managerService = await firestore
        .collection('Services')
        .doc(managerApplications.docs.single.data()['service_id'] as String)
        .get(const GetOptions(source: Source.server));
    expect(managerService.data()?['owner_id'], ownerId);
    expect(managerService.data()?['created_by'], uid);
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.tap(find.text('Phòng').last);
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Phòng R01').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Phòng R01').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Phòng R01'), findsOneWidget);
    await tester.tap(find.text('Phòng R01'));
    await tester.pump();
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Ghi chỉ số').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Ghi chỉ số'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final meterFields = find.byType(TextFormField);
    await tester.enterText(meterFields.at(0), '100');
    await tester.enterText(meterFields.at(1), '155');
    await tester.enterText(meterFields.at(2), '20');
    await tester.enterText(meterFields.at(3), '28');
    await tester.tap(find.text('Xác nhận chỉ số'));
    await tester.pump();
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Đã lưu chỉ số điện nước.').evaluate().isNotEmpty ||
          find.textContaining('Không thể lưu chỉ số:').evaluate().isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(seconds: 1));
    }
    expect(
      find.text('Đã lưu chỉ số điện nước.'),
      findsOneWidget,
      reason: find.textContaining('Không thể lưu chỉ số:').evaluate().isEmpty
          ? 'Manager UI did not confirm the utility reading write.'
          : tester
                .widget<Text>(
                  find.textContaining('Không thể lưu chỉ số:').first,
                )
                .data,
    );
    final readings = await firestore
        .collection('UtilityReadings')
        .where('room_id', isEqualTo: roomId)
        .where('property_id', isEqualTo: propertyId)
        .where(
          'billing_period',
          isEqualTo: '$currentMonth/${selectedPeriod.year}',
        )
        .get(const GetOptions(source: Source.server));
    expect(readings.docs, hasLength(2));
    expect(
      readings.docs.every((doc) => doc.data()['property_id'] == propertyId),
      isTrue,
    );
    expect(
      readings.docs.every((doc) => doc.data()['recorded_by'] == uid),
      isTrue,
    );
    await seed('UtilityRates/$ownerId-electricity-rate', {
      'property_id': propertyId,
      'utility_type': 'ELECTRICITY',
      'unit': 'kWh',
      'unit_price': 3500,
      'effective_from': DateTime.utc(2020),
      'effective_to': null,
      'created_by': ownerId,
    });
    await seed('UtilityRates/$ownerId-water-rate', {
      'property_id': propertyId,
      'utility_type': 'WATER',
      'unit': 'm³',
      'unit_price': 15000,
      'effective_from': DateTime.utc(2020),
      'effective_to': null,
      'created_by': ownerId,
    });
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pushNamed(AppRoutes.managerBills);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 8; attempt++) {
      if (find.text('Danh sách hóa đơn').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Danh sách hóa đơn'), findsOneWidget);
    await tester.tap(find.text('Tạo hóa đơn'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 12; attempt++) {
      if (find.byType(DropdownButtonFormField<String>).evaluate().isNotEmpty ||
          find.textContaining('Không thể tải').evaluate().isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(
      find.byType(DropdownButtonFormField<String>),
      findsOneWidget,
      reason: find
          .byType(Text)
          .evaluate()
          .map((element) => (element.widget as Text).data)
          .join(' | '),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('R01').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Invoice Tenant'), findsOneWidget);
    expect(find.text('Xem trước'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.takeException(), isNull);
    final issueButton = find.byKey(
      const ValueKey('invoice_creation_issue_button'),
    );
    expect(issueButton, findsOneWidget);
    await tester.ensureVisible(issueButton);
    await tester.tap(issueButton);
    await tester.pump();
    for (var attempt = 0; attempt < 40; attempt++) {
      if (find.text('Danh sách hóa đơn').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(
      find.text('Danh sách hóa đơn'),
      findsOneWidget,
      reason: find.textContaining('Không thể tạo hóa đơn').evaluate().isEmpty
          ? 'Issue callback did not return to the Manager invoice list.'
          : tester
                .widget<Text>(
                  find.textContaining('Không thể tạo hóa đơn').first,
                )
                .data,
    );
    final invoices = await firestore
        .collection('Invoices')
        .where('property_id', isEqualTo: propertyId)
        .where('room_id', isEqualTo: roomId)
        .get(const GetOptions(source: Source.server));
    expect(invoices.docs, hasLength(1));
    final issued = invoices.docs.single;
    expect(issued.data()['owner_id'], ownerId);
    expect(issued.data()['created_by'], managerUid);
    expect(issued.data()['total_amount'], greaterThan(0));
    final invoiceId = issued.id;
    Future<FirebaseApp> createRoleApp(String role) => Firebase.initializeApp(
      name: '$role-invoice-reader-$suffix',
      options: FirebaseEnvironment.app.options,
    );

    // Record a real cash payment through the Owner repository in the
    // Emulator. Manager must receive the derived payment event, but has no
    // write access to either the invoice or PaymentTransactions.
    final paymentApp = await createRoleApp('payment-owner');
    final paymentAuth = FirebaseAuth.instanceFor(app: paymentApp);
    await paymentAuth.useAuthEmulator('127.0.0.1', authPort);
    final paymentDb = FirebaseFirestore.instanceFor(app: paymentApp);
    paymentDb.useFirestoreEmulator('127.0.0.1', firestorePort);
    try {
      await paymentAuth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: password,
      );
      final paymentRepository = FirestoreOwnerInvoiceRepository(
        paymentDb,
        paymentAuth,
        FirestoreRoomDataSource(paymentDb, paymentAuth),
      );
      final paymentId = 'manager-payment-notice-$suffix';
      await paymentRepository.recordPayment(
        invoiceId: invoiceId,
        paymentId: paymentId,
        amount: issued.data()['total_amount'] as int,
        paidAt: DateTime.now(),
        note: 'Emulator notification integration',
      );
    } finally {
      await paymentApp.delete();
    }
    final managerNotifications = FirestoreNotificationRepository(
      firestore,
      auth,
    );
    final unreadBeforeOpen = await managerNotifications
        .watchUnreadCount()
        .firstWhere((unreadCount) => unreadCount == 3)
        .timeout(const Duration(seconds: 15));
    expect(unreadBeforeOpen, 3);
    navigator.pushNamed(AppRoutes.managerNotifications);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 16; attempt++) {
      if (find.text('Hóa đơn mới').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Hóa đơn mới'), findsOneWidget);
    expect(find.text('Hóa đơn đã được thanh toán'), findsOneWidget);
    expect(find.text('Hợp đồng mới'), findsOneWidget);
    expect(find.text('Mới'), findsWidgets);
    await tester.tap(find.text('Hóa đơn đã được thanh toán'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    final paymentRead = await firestore
        .collection('ManagerNotificationReads')
        .doc(managerUid)
        .collection('items')
        .doc(
          '${invoiceId}_MANAGER_INVOICE_PAYMENT_manager-payment-notice-$suffix',
        )
        .get(const GetOptions(source: Source.server));
    expect(paymentRead.exists, isTrue);
    expect(paymentRead.get('is_read'), isTrue);
    expect(paymentRead.get('source_collection'), 'Invoices');
    expect(paymentRead.get('source_id'), invoiceId);
    navigator.pop();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Hợp đồng mới'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Chi tiết hợp đồng'), findsOneWidget);
    final managerContractRead = await firestore
        .collection('ManagerNotificationReads')
        .doc(managerUid)
        .collection('items')
        .doc('${contractId}_MANAGER_CONTRACT_CREATED')
        .get(const GetOptions(source: Source.server));
    expect(managerContractRead.exists, isTrue);
    expect(managerContractRead.get('source_collection'), 'Contracts');
    expect(managerContractRead.get('source_id'), contractId);
    navigator.pop();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Hóa đơn mới'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    final managerRead = await firestore
        .collection('ManagerNotificationReads')
        .doc(managerUid)
        .collection('items')
        .doc('${invoiceId}_MANAGER_INVOICE_ISSUED')
        .get(const GetOptions(source: Source.server));
    expect(managerRead.exists, isTrue);
    expect(managerRead.get('manager_id'), managerUid);
    expect(managerRead.get('is_read'), isTrue);
    expect(managerRead.get('source_collection'), 'Invoices');
    expect(managerRead.get('source_id'), invoiceId);
    expect(
      await managerNotifications
          .watchUnreadCount()
          .firstWhere((unreadCount) => unreadCount == 0)
          .timeout(const Duration(seconds: 15)),
      0,
    );
    final details = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: invoiceId)
        .get(const GetOptions(source: Source.server));
    expect(details.docs, isNotEmpty);
    final ownerNoticeRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/Notifications/${invoiceId}_OWNER',
      ),
    );
    ownerNoticeRequest.headers.set('Authorization', 'Bearer owner');
    final ownerNoticeResponse = await ownerNoticeRequest.close();
    expect(ownerNoticeResponse.statusCode, 200);
    final tenantNoticeRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/Notifications/${invoiceId}_TENANT',
      ),
    );
    tenantNoticeRequest.headers.set('Authorization', 'Bearer owner');
    final tenantNoticeResponse = await tenantNoticeRequest.close();
    expect(tenantNoticeResponse.statusCode, 200);

    expect(issued.data()['tenant_user_id'], tenantUid);
    final issuedTotalText = formatVnd(issued.data()['total_amount'] as int);

    // Read the exact Manager-issued invoice through both real client
    // repositories. This exercises Owner and Tenant Rules against the same
    // document ID after the Manager's atomic issue transaction.
    // Independent Auth clients avoid ending the Manager session while its
    // Router remains mounted. All clients read the same Emulator documents.
    final ownerApp = await createRoleApp('owner');
    final ownerAuth = FirebaseAuth.instanceFor(app: ownerApp);
    await ownerAuth.useAuthEmulator('127.0.0.1', authPort);
    final ownerDb = FirebaseFirestore.instanceFor(app: ownerApp);
    ownerDb.useFirestoreEmulator('127.0.0.1', firestorePort);
    try {
      await ownerAuth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: password,
      );
      final ownerReader = FirestoreOwnerInvoiceRepository(
        ownerDb,
        ownerAuth,
        FirestoreRoomDataSource(ownerDb, ownerAuth),
      );
      final ownerInvoice = await ownerReader.getInvoice(invoiceId);
      expect(ownerInvoice?.id, invoiceId);
      expect(ownerInvoice?.total, issued.data()['total_amount']);
      final ownerAuthRepository = FirebaseAuthRepository(
        FirebaseAuthDataSource(ownerAuth),
        FirestoreAuthDataSource(ownerDb),
      );
      final ownerAuthCubit = AuthCubit(
        signIn: SignInWithCredentials(ownerAuthRepository),
        signOut: SignOut(ownerAuthRepository),
        session: ManageAuthSession(ownerAuthRepository),
      );
      await ownerAuthCubit.start();
      final ownerBillsCubit = OwnerBillListCubit(GetOwnerBills(ownerReader));
      await ownerBillsCubit.load();
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: ownerAuthCubit),
            BlocProvider.value(value: ownerBillsCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const OwnerBillListPage(
              bottomNavigationBar: SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Danh sách hóa đơn'), findsOneWidget);
      expect(find.textContaining(issuedTotalText), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await ownerBillsCubit.close();
      await ownerAuthCubit.close();

      // Revoke bills server-side while the Manager still holds a previously
      // granted client context. Rules must reject the next invoice write.
      await ownerDb.collection('ManagerAssignments').doc(managerUid).update({
        'permissions': ['rooms', 'services', 'utilityReadings'],
        'updated_at': FieldValue.serverTimestamp(),
      });
      final staleManagerWriter = ManagerInvoiceCreationRepository(
        inner: ownerBillRepository,
        access: ManagerAccess(
          assignment: managerAssignment,
          propertyName: 'Assigned Test House',
        ),
      );
      await expectLater(
        staleManagerWriter.createInvoice(
          InvoiceCreationRequest(
            roomId: roomId,
            propertyId: propertyId,
            billingPeriod: '11/2026',
            dueDate: DateTime(2026, 12, 5),
            serviceQuantities: const {},
            electricityMode: InvoiceElectricityBillingMode.byPerson,
            waterMode: InvoiceWaterBillingMode.fixedPerRoom,
            electricityPersonCount: 2,
            electricityUnitPrice: 32000,
            waterUnitPrice: 80000,
          ),
        ),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    } finally {
      await ownerApp.delete();
    }

    final tenantApp = await createRoleApp('tenant');
    final tenantAuth = FirebaseAuth.instanceFor(app: tenantApp);
    await tenantAuth.useAuthEmulator('127.0.0.1', authPort);
    final tenantDb = FirebaseFirestore.instanceFor(app: tenantApp);
    tenantDb.useFirestoreEmulator('127.0.0.1', firestorePort);
    try {
      await tenantAuth.signInWithEmailAndPassword(
        email: tenantEmail,
        password: password,
      );
      final tenantReader = FirestoreTenantBillRepository(tenantDb, tenantAuth);
      final tenantInvoices = await tenantReader.getInvoices(tenantUid);
      final tenantInvoice = tenantInvoices.singleWhere(
        (item) => item.id == invoiceId,
      );
      expect(tenantInvoice.total, issued.data()['total_amount']);
      expect(tenantInvoice.paidAmount, issued.data()['total_amount']);
      final tenantAuthRepository = FirebaseAuthRepository(
        FirebaseAuthDataSource(tenantAuth),
        FirestoreAuthDataSource(tenantDb),
      );
      final tenantAuthCubit = AuthCubit(
        signIn: SignInWithCredentials(tenantAuthRepository),
        signOut: SignOut(tenantAuthRepository),
        session: ManageAuthSession(tenantAuthRepository),
      );
      await tenantAuthCubit.start();
      final tenantBillsCubit = TenantBillCubit(GetTenantInvoices(tenantReader));
      await tenantBillsCubit.watch(tenantUid);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: tenantAuthCubit),
            BlocProvider.value(value: tenantBillsCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TenantBillListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quản lý hóa đơn'), findsOneWidget);
      expect(find.textContaining(issuedTotalText), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await tenantBillsCubit.close();
      await tenantAuthCubit.close();
      final tenantNotices = await FirestoreNotificationRepository(
        tenantDb,
        tenantAuth,
      ).watchNotifications().first.timeout(const Duration(seconds: 10));
      expect(
        tenantNotices.any((notice) => notice.invoiceId == invoiceId),
        isTrue,
      );
      expect(
        tenantNotices.any(
          (notice) =>
              notice.invoiceId == invoiceId &&
              notice.type == InAppNotificationType.invoicePaymentReceived,
        ),
        isTrue,
      );
    } finally {
      await tenantApp.delete();
    }
  });
}
