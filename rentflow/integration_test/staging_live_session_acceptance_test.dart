import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/contract/presentation/bloc/contract_termination_cubit.dart';
import 'package:rentflow/features/contract/presentation/pages/contract_termination_page.dart';
import 'package:rentflow/features/assignment/domain/repositories/manager_activation_repository.dart';
import 'package:rentflow/features/assignment/presentation/bloc/manager_detail_cubit.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/tenant/dashboard/presentation/pages/tenant_notifications_page.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/lifecycle/data/lifecycle_api_data_source.dart';
import 'package:rentflow/features/utility/presentation/bloc/utility_rate_cubit.dart';
import 'package:rentflow/features/tenant/bill/domain/entities/tenant_bill_invoice.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/data/datasources/billing_api_data_source.dart';
import 'package:rentflow/features/bill/presentation/bloc/invoice_creation_cubit.dart';
import 'package:rentflow/features/bill/presentation/pages/invoice_creation_page.dart';
import 'package:rentflow/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FirebaseEnvironment.initialize();
  });

  testWidgets('current Staging session opens real role UI and hosted API', (
    tester,
  ) async {
    expect(FirebaseEnvironment.environment, 'staging');
    expect(FirebaseEnvironment.app.options.projectId, 'rentflow-staging-2026');
    expect(FirebaseEnvironment.apiBaseUrl, isNotEmpty);

    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    const automatedAuth = bool.fromEnvironment('STAGING_TEST_AUTH_ENABLED');
    const testRole = String.fromEnvironment('STAGING_TEST_AUTH_ROLE');
    const testEmail = String.fromEnvironment('STAGING_TEST_AUTH_EMAIL');
    const testPassword = String.fromEnvironment('STAGING_TEST_AUTH_PASSWORD');
    if (automatedAuth) {
      expect(FirebaseEnvironment.environment, 'staging');
      expect(
        FirebaseEnvironment.app.options.projectId,
        'rentflow-staging-2026',
      );
      expect(
        Uri.parse(FirebaseEnvironment.apiBaseUrl).host,
        'rentflow-backend-staging.vercel.app',
      );
      const testAccounts = <String, String>{
        'owner': 'owner.rfstg@rentflow.invalid',
        'manager': 'manager.acceptance.rfstg@rentflow.invalid',
        'manager-notification': 'manager.notification.rfstg@rentflow.invalid',
        'tenant-old': 'tenant.rfstg@rentflow.invalid',
        'tenant-replacement': 'tenant.replacement.rfstg@rentflow.invalid',
      };
      expect(testAccounts[testRole], testEmail);
      expect(testPassword, isNotEmpty);
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: testEmail,
        password: testPassword,
      );
    }
    final user = await auth.authStateChanges().first.timeout(
      const Duration(seconds: 15),
    );
    expect(user, isNotNull, reason: 'Keep the existing Staging sign-in.');
    await user!.reload();
    final activeUser = auth.currentUser;
    expect(activeUser, isNotNull);
    expect(activeUser!.emailVerified, isTrue);

    final idToken = await activeUser.getIdToken(true);
    expect(idToken, isNotEmpty);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    late int apiStatus;
    late String apiRole;
    var ownerCanPreviewFixture = false;
    try {
      final request = await client.getUrl(
        Uri.parse('${FirebaseEnvironment.apiBaseUrl}/api/auth/me'),
      );
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      apiStatus = response.statusCode;
      final body = jsonDecode(await utf8.decoder.bind(response).join());
      final bodyMap = body as Map<String, dynamic>;
      final bodyData = bodyMap['data'];
      apiRole = bodyData is Map<String, dynamic>
          ? bodyData['role'] as String? ?? ''
          : bodyMap['error'] is Map<String, dynamic> &&
                (bodyMap['error'] as Map<String, dynamic>)['code'] ==
                    'MANAGER_ASSIGNMENT_INACTIVE'
          ? 'MANAGER_REVOKED'
          : '';
      if (apiRole == 'OWNER') {
        final previewRequest = await client.getUrl(
          Uri.parse(
            '${FirebaseEnvironment.apiBaseUrl}/api/contracts/'
            'rfstg_contract_paid/termination-preview',
          ),
        );
        previewRequest.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $idToken',
        );
        final previewResponse = await previewRequest.close().timeout(
          const Duration(seconds: 20),
        );
        final preview =
            jsonDecode(await utf8.decoder.bind(previewResponse).join())
                as Map<String, dynamic>;
        ownerCanPreviewFixture =
            previewResponse.statusCode == 200 &&
            (preview['data'] as Map<String, dynamic>)['contract']['id'] ==
                'rfstg_contract_paid';
      }
    } finally {
      client.close(force: true);
    }
    if (const bool.fromEnvironment('STAGING_EXPECT_MANAGER_REVOKED')) {
      expect(
        activeUser.email,
        anyOf(
          'manager.acceptance.rfstg@rentflow.invalid',
          'manager.notification.rfstg@rentflow.invalid',
        ),
      );
      expect(apiStatus, 403);
      expect(apiRole, 'MANAGER_REVOKED');
      final propertyId = const String.fromEnvironment(
        'STAGING_REVOKED_MANAGER_PROPERTY_ID',
      );
      expect(propertyId, isNotEmpty);
      final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
      await expectLater(
        db.collection('Properties').doc(propertyId).get(),
        throwsA(
          isA<FirebaseException>().having(
            (error) => error.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 20),
      );
      expect(find.text('Lời mời đã bị thu hồi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      return;
    }
    expect(apiStatus, 200);

    await tester.pumpWidget(const MyApp());
    if (apiRole == 'MANAGER') {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      await tester.pump();
    } else {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 20),
      );
    }

    if (apiRole == 'OWNER') {
      expect(activeUser.email, 'owner.rfstg@rentflow.invalid');
      expect(ownerCanPreviewFixture, isTrue);
      expect(find.text('Staging Owner!'), findsOneWidget);
      expect(
        find.text('Chưa thể tải dữ liệu bảng điều khiển. Hãy thử lại.'),
        findsNothing,
      );
      expect(find.text('Tổng phòng'), findsOneWidget);
      if (const bool.fromEnvironment('STAGING_OPEN_PAYOS_SETUP')) {
        final dashboardContext = tester.element(find.text('Staging Owner!'));
        Navigator.of(dashboardContext).pushNamed(AppRoutes.paymentSetup);
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 20),
        );
        expect(find.text('Thiết lập thanh toán online'), findsOneWidget);
        expect(find.text('Chưa kết nối'), findsWidgets);
        expect(find.text('Client ID'), findsOneWidget);
        expect(find.text('API Key'), findsOneWidget);
        expect(find.text('Checksum Key'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      if (const bool.fromEnvironment('STAGING_RUN_TERMINATION_PREVIEW')) {
        await _runTerminationPreviewRouterAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CONTRACT_PDF')) {
        await _runContractPdfRouterAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_DELETE')) {
        await _runOwnerInvoiceDeletionAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_OWNER_LIFECYCLE_FIXTURES')) {
        await _runOwnerProfileServiceNotificationAcceptance(
          tester,
          ownerUid: activeUser.uid,
        );
      }
      if (const bool.fromEnvironment('STAGING_RUN_OWNER_NOTIFICATION_ONLY')) {
        await _runOwnerNotificationOnlyAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_UTILITY_READING_DELETE')) {
        await _runUnusedUtilityReadingDeletionAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_UNUSED_SERVICE_DELETE')) {
        await _runUnusedServiceDeletionAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_UNUSED_RATE_DELETE')) {
        await _runUnusedUtilityRateDeletionAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_USED_RATE_ARCHIVE')) {
        await _runUsedUtilityRateArchiveAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_MANAGER_INVITE_REVOKE')) {
        await _runManagerInvitationRevocationAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment(
        'STAGING_RUN_NOTIFICATION_MANAGER_SETUP',
      )) {
        await _runNotificationManagerSetupAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment(
        'STAGING_SET_MANAGER_NOTIFICATION_SCOPE',
      )) {
        await _setManagerNotificationScopeAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_ACTIVE_MANAGER_REVOKE')) {
        await _runActiveManagerRevocationAcceptance(
          tester,
          activeUser.uid,
          managerEmail: const String.fromEnvironment(
            'STAGING_NOTIFICATION_MANAGER_EMAIL',
            defaultValue: 'manager.acceptance.rfstg@rentflow.invalid',
          ),
        );
      }
      if (const bool.fromEnvironment('STAGING_RUN_MANAGER_MAINTENANCE_GRANT')) {
        await _grantManagerMaintenanceForAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_TENANT_INVITE_REVOKE')) {
        await _runTenantInvitationRevocationAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_HISTORICAL_ARCHIVE')) {
        await _runHistoricalRoomAndPropertyArchiveAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CONTRACT_DELETE_DENY')) {
        await _runContractDeletionDenialAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CONTRACT_LIFECYCLE')) {
        await _runContractDeletionAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CROSS_OWNER_DENY')) {
        await _runCrossOwnerLifecycleDenialAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CUTOVER_ROLL_FORWARD')) {
        await _runCutoverRollForwardAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_REPLACEMENT_LINK')) {
        await _createReplacementTenantInvitation(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_REPLACEMENT_APPROVE')) {
        await _approveReplacementTenantInvitation(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_REPLACEMENT_INVOICE')) {
        await _runReplacementInvoiceIssueAcceptance(tester);
      }
      if (const bool.fromEnvironment(
        'STAGING_RUN_ROOM_REPLACEMENT_PERIOD_INVOICE',
      )) {
        await _runRoomReplacementPeriodInvoiceAcceptance(
          tester,
          activeUser.uid,
        );
      }
      if (const bool.fromEnvironment('STAGING_RUN_LIFECYCLE')) {
        await _runOwnerLifecycleAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_LIFECYCLE_DELETE')) {
        await _runUnusedPropertyDeletionAcceptance(
          tester,
          ownerUid: activeUser.uid,
        );
      }
    } else if (apiRole == 'TENANT') {
      expect(
        activeUser.email,
        anyOf(
          'tenant.rfstg@rentflow.invalid',
          'tenant.replacement.rfstg@rentflow.invalid',
          const String.fromEnvironment('STAGING_REPLACEMENT_EMAIL'),
        ),
      );
      if (activeUser.email == 'tenant.rfstg@rentflow.invalid') {
        expect(find.text('Staging Tenant'), findsOneWidget);
      } else {
        expect(find.text('Không thể đăng nhập'), findsNothing);
      }
      if (const bool.fromEnvironment('STAGING_RUN_LIFECYCLE')) {
        await _runTenantLifecycleAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_REPLACEMENT_SUBMIT')) {
        await _submitReplacementTenantInvitation(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_REPLACEMENT_READ')) {
        await _runReplacementTenantReadAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_ARCHIVED_CONTRACT_HISTORY')) {
        await _runArchivedContractHistoryAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_MANAGER_BILLING')) {
        await _runManagerBillingAcceptance(tester);
      }
      if (const bool.fromEnvironment('STAGING_RUN_TENANT_REPAIR_CANCEL')) {
        await _runTenantRepairCancellationAcceptance(tester);
      }
      if (const bool.fromEnvironment(
        'STAGING_RUN_TENANT_NOTIFICATION_DELETE',
      )) {
        await _runTenantNotificationDeletionAcceptance(tester, activeUser.uid);
      }
      if (const bool.fromEnvironment('STAGING_RUN_CROSS_TENANT_DENY')) {
        await _runFormerTenantCrossTenantDenialAcceptance(
          tester,
          activeUser.uid,
        );
      }
    } else if (apiRole == 'MANAGER') {
      expect(
        activeUser.email,
        anyOf(
          'manager.acceptance.rfstg@rentflow.invalid',
          'manager.notification.rfstg@rentflow.invalid',
        ),
      );
      if (const bool.fromEnvironment('STAGING_RUN_MANAGER_BILLING')) {
        await _runManagerBillingAcceptance(tester);
      }
      if (const bool.fromEnvironment(
        'STAGING_RUN_MANAGER_NOTIFICATION_DELETE',
      )) {
        await _runManagerNotificationDeletionAcceptance(tester, activeUser.uid);
      }
    } else {
      fail('Unexpected Staging role for this Owner/Tenant acceptance target.');
    }
    expect(FirebaseEnvironment.app.options.projectId, 'rentflow-staging-2026');
    expect(tester.takeException(), isNull);
  });
}

Future<void> _runContractPdfRouterAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  expect(FirebaseEnvironment.environment, 'staging');
  expect(FirebaseEnvironment.app.options.projectId, 'rentflow-staging-2026');
  const contractId = String.fromEnvironment(
    'STAGING_CONTRACT_DOCUMENT_ID',
    defaultValue: 'rfstg_contract_paid',
  );
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final contractSnapshot = await db
      .collection('Contracts')
      .doc(contractId)
      .get(const GetOptions(source: Source.server));
  final contract = contractSnapshot.data();
  expect(contract, isNotNull);
  expect(contract!['owner_id'], ownerUid);
  final propertyId = contract['property_id'] as String;
  final roomId = contract['room_id'] as String;
  final tenantId = contract['tenant_id'] as String;
  final reads = await Future.wait([
    db.collection('Properties').doc(propertyId).get(),
    db.collection('Rooms').doc(roomId).get(),
    db.collection('Tenants').doc(tenantId).get(),
  ]);
  final propertyName = reads[0].data()?['property_name'] as String;
  final roomData = reads[1].data()!;
  final roomCode = (roomData['room_number'] ?? roomData['room_code']) as String;
  final tenantName = reads[2].data()?['full_name'] as String;

  // Seed only a synthetic local PDF template in the app sandbox. No Firestore
  // document is created or changed by this acceptance flow.
  final asset = await rootBundle.load(
    'integration_test/fixtures/contract-template-synthetic.pdf',
  );
  final support = await getApplicationSupportDirectory();
  final ownerKey = sha256.convert(ownerUid.codeUnits).toString();
  final templateDirectory = Directory(
    '${support.path}${Platform.pathSeparator}contract_templates${Platform.pathSeparator}$ownerKey',
  );
  await templateDirectory.create(recursive: true);
  final templateFile = File(
    '${templateDirectory.path}${Platform.pathSeparator}template.pdf',
  );
  await templateFile.writeAsBytes(
    asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
    flush: true,
  );

  final dashboardContext = tester.element(find.text('Staging Owner!'));
  Navigator.of(dashboardContext).pushNamed(AppRoutes.contractDocuments);
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 30),
  );
  expect(find.text('Tải lên hợp đồng'), findsOneWidget);
  expect(find.text('Mẫu hợp đồng PDF đã lưu trên thiết bị'), findsOneWidget);

  final dropdowns = find.byType(DropdownButtonFormField<String>);
  expect(dropdowns, findsNWidgets(3));
  await tester.tap(dropdowns.at(0));
  await tester.pumpAndSettle();
  await tester.tap(find.text(propertyName).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Phòng $roomCode').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<String>).at(2));
  await tester.pumpAndSettle();
  await tester.tap(find.text('$contractId · $tenantName').last);
  await tester.pumpAndSettle();

  final generate = find.text('Tạo PDF hợp đồng');
  await tester.ensureVisible(generate);
  await tester.pumpAndSettle();
  await tester.tap(generate);
  await tester.pump();
  // Give the Cubit time to enter loading before checking for a terminal state;
  // the hosted request may finish between the tap and the first pump.
  for (var attempt = 0; attempt < 120; attempt += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    if (find.textContaining('Đã tạo bản PDF').evaluate().isNotEmpty ||
        find.text('Tạo PDF hợp đồng').evaluate().isNotEmpty) {
      break;
    }
  }
  final generatedLabel = find.textContaining('Đã tạo bản PDF');
  if (generatedLabel.evaluate().isEmpty) {
    final visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .where((value) => value.isNotEmpty)
        .join(' | ');
    fail('PDF creation did not complete successfully. Visible UI: $visibleText');
  }
  expect(generatedLabel, findsOneWidget);
  expect(find.text('Tạo PDF hợp đồng'), findsNothing);
  expect(find.text('Cập nhật bản xem trước'), findsOneWidget);
  final preview = find.text('Xem trước, tải xuống hoặc chia sẻ');
  await tester.ensureVisible(preview);
  await tester.pumpAndSettle();
  await tester.tap(preview);
  await tester.pumpAndSettle();
  expect(find.text('Xem trước hợp đồng PDF'), findsOneWidget);
  expect(find.text('Mở xem trước PDF'), findsOneWidget);
  expect(find.text('Chia sẻ / Lưu vào Tệp'), findsOneWidget);
  expect(tester.takeException(), isNull);
  await templateFile.delete();
}

Future<void> _runManagerNotificationDeletionAcceptance(
  WidgetTester tester,
  String managerUid,
) async {
  const requestId = String.fromEnvironment('STAGING_MANAGER_NOTICE_REQUEST_ID');
  expect(requestId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final requestRef = db.collection('MaintenanceRequests').doc(requestId);
  final requestBefore = await requestRef.get(
    const GetOptions(source: Source.server),
  );
  expect(requestBefore.exists, isTrue);
  expect(requestBefore.data()?['request_status'], 'PENDING');
  const propertyId = 'rfstg_property_01';
  expect(requestBefore.data()?['property_id'], propertyId);
  final assignment = await db
      .collection('ManagerAssignments')
      .doc(managerUid)
      .get(const GetOptions(source: Source.server));
  expect(assignment.data()?['status'], 'ACTIVE');
  expect(requestBefore.data()?['owner_id'], assignment.data()?['owner_id']);
  expect(assignment.data()?['account_status'], 'ACTIVE');
  expect((assignment.data()?['permissions'] as List), contains('maintenance'));
  expect((assignment.data()?['property_ids'] as List), contains(propertyId));
  final assignedProperty = await db
      .collection('ManagerAssignments')
      .doc(managerUid)
      .collection('properties')
      .doc(propertyId)
      .get(const GetOptions(source: Source.server));
  expect(
    assignedProperty.exists,
    isTrue,
    reason:
        'The ManagerGate resolves scope from this assignment subcollection.',
  );
  final scopedProperty = await db
      .collection('Properties')
      .doc(propertyId)
      .get(const GetOptions(source: Source.server));
  expect(scopedProperty.data()?['owner_id'], assignment.data()?['owner_id']);
  final managerScopedRequests = await db
      .collection('MaintenanceRequests')
      .where('property_id', isEqualTo: propertyId)
      .get(const GetOptions(source: Source.server));
  expect(managerScopedRequests.docs.any((doc) => doc.id == requestId), isTrue);
  final ownerScopedRequests = await db
      .collection('MaintenanceRequests')
      .where('property_id', isEqualTo: propertyId)
      .where('owner_id', isEqualTo: assignment.data()?['owner_id'])
      .get(const GetOptions(source: Source.server));
  expect(ownerScopedRequests.docs.any((doc) => doc.id == requestId), isTrue);
  await db
      .collection('ManagerNotificationReads')
      .doc(managerUid)
      .collection('items')
      .where('manager_id', isEqualTo: managerUid)
      .where('is_read', isEqualTo: true)
      .get(const GetOptions(source: Source.server));
  final managerData = assignment.data()!;
  final granted = (managerData['permissions'] as List).whereType<String>();
  for (final permission in granted) {
    if (permission == 'maintenance') {
      await db
          .collection('MaintenanceRequests')
          .where('property_id', isEqualTo: propertyId)
          .where('owner_id', isEqualTo: managerData['owner_id'])
          .get(const GetOptions(source: Source.server));
    }
    if (permission == 'bills') {
      await db
          .collection('Invoices')
          .where('property_id', isEqualTo: propertyId)
          .where('owner_id', isEqualTo: managerData['owner_id'])
          .where(
            'invoice_status',
            whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
          )
          .get(const GetOptions(source: Source.server));
    }
    if (permission == 'contracts') {
      await db
          .collection('Contracts')
          .where('property_id', isEqualTo: propertyId)
          .where('owner_id', isEqualTo: managerData['owner_id'])
          .get(const GetOptions(source: Source.server));
    }
    try {
      await db
          .collection('Notifications')
          .where('recipient_role', isEqualTo: 'MANAGER')
          .where('recipient_property_id', isEqualTo: propertyId)
          .where('required_permission', isEqualTo: permission)
          .where('owner_id', isEqualTo: managerData['owner_id'])
          .get(const GetOptions(source: Source.server));
    } on FirebaseException catch (error) {
      fail(
        'Manager scoped Notifications query failed for $permission '
        '(code=${error.code}, message=${error.message}).',
      );
    }
  }
  try {
    await db
        .collection('Notifications')
        .where('recipient_manager_id', isEqualTo: managerUid)
        .where('recipient_role', isEqualTo: 'MANAGER')
        .where('notification_type', isEqualTo: 'MANAGER_ASSIGNMENT_UPDATED')
        .where('owner_id', isEqualTo: managerData['owner_id'])
        .get(const GetOptions(source: Source.server));
  } on FirebaseException catch (error) {
    fail(
      'Manager personal Notifications query failed '
      '(code=${error.code}, message=${error.message}).',
    );
  }
  expect(
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).currentUser?.uid,
    managerUid,
  );
  try {
    await FirestoreNotificationRepository(
      db,
      FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
    ).watchNotifications().first.timeout(const Duration(seconds: 12));
  } catch (error) {
    fail('Manager notification repository stream failed: $error');
  }
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.managerNotifications));
  await _waitForManagerNotificationRoute(tester);
  expect(find.text('Thông báo'), findsWidgets);
  final titles = find.text('Yêu cầu sửa chữa mới');
  for (var attempt = 0; attempt < 40; attempt++) {
    if (titles.evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  if (titles.evaluate().isEmpty) {
    final streamErrorVisible = find
        .text('Không thể tải thông báo')
        .evaluate()
        .isNotEmpty;
    final emptyStateVisible = find
        .text('Bạn chưa có thông báo nào.')
        .evaluate()
        .isNotEmpty;
    final gateTitles = <String>[
      'Không thể kiểm tra quyền truy cập',
      'Chưa được cấp quyền',
      'Không tìm thấy quyền quản lý',
      'Lời mời đang chờ được chấp nhận',
      'Quyền truy cập đã bị thu hồi.',
      'Tài khoản quản lý đã bị khóa.',
    ].where((title) => find.text(title).evaluate().isNotEmpty).toList();
    final descriptionVisible = find
        .text('Thông báo mới nhất dành cho tài khoản của bạn.')
        .evaluate()
        .isNotEmpty;
    fail(
      'Scoped Manager notification stream did not render the fixture '
      '(error=$streamErrorVisible, empty=$emptyStateVisible, '
      'gate=$gateTitles, body=$descriptionVisible).',
    );
  }
  expect(titles, findsWidgets);
  final visibleNotificationCount = titles.evaluate().length;
  for (var attempt = 0; attempt < 20; attempt++) {
    final badgeText = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(NavigationBar).first,
            matching: find.byType(Text),
          ),
        )
        .map((widget) => widget.data ?? '')
        .where((text) => RegExp(r'^\d+\+?$').hasMatch(text));
    if (badgeText.isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  final initialBadgeText = tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(NavigationBar).first,
          matching: find.byType(Text),
        ),
      )
      .map((widget) => widget.data ?? '')
      .where((text) => RegExp(r'^\d+\+?$').hasMatch(text));
  expect(initialBadgeText, isNotEmpty);

  await tester.tap(find.text('Sửa chữa').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hợp đồng').first);
  await tester.pumpAndSettle();
  expect(find.text('0 đã chọn'), findsNothing);
  await tester.tap(find.text('Sửa chữa').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Tất cả').first);
  await tester.pumpAndSettle();

  final appBarMenu = find.byTooltip('Thao tác thông báo');
  await tester.tap(appBarMenu);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Đánh dấu tất cả đã đọc'));
  await tester.pumpAndSettle();
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final repository = FirestoreNotificationRepository(
    db,
    auth,
    LifecycleApiDataSource(auth: auth, baseUrl: FirebaseEnvironment.apiBaseUrl),
  );
  final notificationCount = await repository
      .watchNotifications()
      .firstWhere(
        (notifications) =>
            notifications.length > 1 &&
            notifications.every((notification) => notification.isRead),
      )
      .timeout(const Duration(seconds: 15));
  expect(notificationCount.length, greaterThan(1));
  await tester.pumpAndSettle(const Duration(seconds: 1));
  final navTextAfterRead = tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(NavigationBar).first,
          matching: find.byType(Text),
        ),
      )
      .map((widget) => widget.data)
      .whereType<String>();
  expect(
    navTextAfterRead.where((text) => RegExp(r'^\d+\+?$').hasMatch(text)),
    isEmpty,
  );

  await tester.longPress(titles.first);
  await tester.pumpAndSettle();
  expect(find.text('1 đã chọn'), findsOneWidget);
  await tester.tap(find.byTooltip('Chọn tất cả trong tab hiện tại'));
  await tester.pumpAndSettle();
  expect(find.text('${notificationCount.length} đã chọn'), findsOneWidget);
  final checkboxCount = notificationCount.length;
  await tester.tap(find.byTooltip('Xóa đã chọn'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa thông báo đã chọn?'), findsOneWidget);
  expect(
    find.textContaining('Sẽ xóa $checkboxCount thông báo'),
    findsOneWidget,
  );
  await tester.tap(find.text('Xóa').last);
  for (var attempt = 0; attempt < 20; attempt++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (titles.evaluate().isEmpty) break;
  }
  expect(titles, findsNothing);
  expect(visibleNotificationCount, greaterThan(0));
  final retainedRequest = await requestRef.get(
    const GetOptions(source: Source.server),
  );
  expect(retainedRequest.exists, isTrue);
  expect(retainedRequest.data()?['request_status'], 'PENDING');

  const foreignNotificationId = String.fromEnvironment(
    'STAGING_FOREIGN_NOTIFICATION_ID',
  );
  expect(foreignNotificationId, isNotEmpty);
  final foreignRef = db.collection('Notifications').doc(foreignNotificationId);
  await expectLater(
    foreignRef.get(const GetOptions(source: Source.server)),
    throwsA(
      isA<FirebaseException>().having(
        (error) => error.code,
        'code',
        'permission-denied',
      ),
    ),
  );
  await expectLater(
    foreignRef.update({'is_read': true}),
    throwsA(
      isA<FirebaseException>().having(
        (error) => error.code,
        'code',
        'permission-denied',
      ),
    ),
  );
  await expectLater(
    repository.hide(foreignNotificationId),
    throwsA(isA<LifecycleApiException>()),
  );
}

Future<void> _waitForManagerNotificationRoute(WidgetTester tester) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.pump();
    if (find
            .text('Thông báo mới nhất dành cho tài khoản của bạn.')
            .evaluate()
            .isNotEmpty ||
        find.text('Không thể kiểm tra quyền truy cập').evaluate().isNotEmpty ||
        find.text('Chưa được cấp quyền').evaluate().isNotEmpty ||
        find.text('Không tìm thấy quyền quản lý').evaluate().isNotEmpty) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
  }
}

Future<void> _runTenantInvitationRevocationAcceptance(
  WidgetTester tester,
) async {
  const contractId = String.fromEnvironment('STAGING_INVITE_CONTRACT_ID');
  const tenantId = String.fromEnvironment('STAGING_INVITE_TENANT_ID');
  const invitationId = String.fromEnvironment('STAGING_TENANT_INVITATION_ID');
  expect(contractId, isNotEmpty);
  expect(tenantId, isNotEmpty);
  expect(invitationId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final contract = await db.collection('Contracts').doc(contractId).get();
  final tenant = await db.collection('Tenants').doc(tenantId).get();
  final invitationRef = db
      .collection('TenantLinkInvitations')
      .doc(invitationId);
  final before = await invitationRef.get(
    const GetOptions(source: Source.server),
  );
  expect(contract.exists, isTrue);
  expect(tenant.exists, isTrue);
  expect(contract.data()?['tenant_id'], tenantId);
  expect(tenant.data()?['user_id'], isNull);
  expect(before.data()?['status'], 'PENDING');
  expect(before.data()?['tenant_id'], tenantId);

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Hợp đồng thuê phòng'), findsOneWidget);
  await _reveal(tester, find.text('Xem yêu cầu'));
  await tester.tap(find.text('Xem yêu cầu'));
  await tester.pumpAndSettle(const Duration(seconds: 1));
  expect(find.text('Yêu cầu liên kết'), findsOneWidget);
  final pending = find.text('Lời mời · PENDING');
  expect(pending, findsOneWidget);
  await _reveal(tester, pending);
  await tester.tap(pending);
  await tester.pumpAndSettle();
  final cancel = find.text('Hủy lời mời');
  await _reveal(tester, cancel);
  await tester.tap(cancel);
  await tester.pumpAndSettle(const Duration(seconds: 1));
  final after = await invitationRef.get(
    const GetOptions(source: Source.server),
  );
  expect(after.data()?['status'], 'CANCELLED');
  expect(after.data()?['tenant_id'], tenantId);
  expect((await tenant.reference.get()).exists, isTrue);
  expect((await contract.reference.get()).exists, isTrue);
}

Future<void> _runHistoricalRoomAndPropertyArchiveAcceptance(
  WidgetTester tester,
) async {
  const propertyId = String.fromEnvironment('STAGING_HISTORY_PROPERTY_ID');
  const roomId = String.fromEnvironment('STAGING_HISTORY_ROOM_ID');
  const contractId = String.fromEnvironment('STAGING_HISTORY_CONTRACT_ID');
  const propertyName = String.fromEnvironment('STAGING_HISTORY_PROPERTY_NAME');
  expect(propertyId, isNotEmpty);
  expect(roomId, isNotEmpty);
  expect(contractId, isNotEmpty);
  expect(propertyName, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final propertyRef = db.collection('Properties').doc(propertyId);
  final roomRef = db.collection('Rooms').doc(roomId);
  final contractRef = db.collection('Contracts').doc(contractId);
  expect((await propertyRef.get()).exists, isTrue);
  expect((await roomRef.get()).exists, isTrue);
  expect((await contractRef.get()).data()?['contract_status'], 'ENDED');

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.roomDetails, arguments: roomId));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết phòng'), findsOneWidget);
  await _reveal(tester, find.text('Xóa hoặc lưu trữ phòng'));
  await tester.tap(find.text('Xóa hoặc lưu trữ phòng'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc lưu trữ phòng?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final archivedRoom = await roomRef.get(
    const GetOptions(source: Source.server),
  );
  expect(archivedRoom.exists, isTrue);
  expect(archivedRoom.data()?['archived_at'], isNotNull);
  expect(
    (await contractRef.get(const GetOptions(source: Source.server))).exists,
    isTrue,
  );

  unawaited(navigator.pushNamed(AppRoutes.houses));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final title = find.text('Nhà trọ $propertyName');
  expect(title, findsOneWidget);
  final containers = find.ancestor(of: title, matching: find.byType(Container));
  Finder? menu;
  for (var index = 0; index < containers.evaluate().length; index++) {
    final candidate = find.descendant(
      of: containers.at(index),
      matching: find.byTooltip('Thao tác nhà trọ'),
    );
    if (candidate.evaluate().isNotEmpty) {
      menu = candidate.first;
      break;
    }
  }
  expect(menu, isNotNull);
  await tester.tap(menu!);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xóa nhà trọ'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc lưu trữ nhà trọ?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final archivedProperty = await propertyRef.get(
    const GetOptions(source: Source.server),
  );
  expect(archivedProperty.data()?['property_status'], 'INACTIVE');
  expect(
    (await roomRef.get(const GetOptions(source: Source.server))).exists,
    isTrue,
  );
  expect(
    (await contractRef.get(const GetOptions(source: Source.server))).exists,
    isTrue,
  );
}

Future<void> _runCrossOwnerLifecycleDenialAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const propertyId = String.fromEnvironment('STAGING_FOREIGN_PROPERTY_ID');
  expect(propertyId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final propertyRef = db.collection('Properties').doc(propertyId);
  await expectLater(
    propertyRef.get(const GetOptions(source: Source.server)),
    throwsA(
      isA<FirebaseException>().having(
        (error) => error.code,
        'code',
        'permission-denied',
      ),
    ),
  );
  final token = await FirebaseAuth.instanceFor(
    app: FirebaseEnvironment.app,
  ).currentUser!.getIdToken(true);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.deleteUrl(
      Uri.parse(
        '${FirebaseEnvironment.apiBaseUrl}/api/lifecycle/properties/$propertyId',
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(const Duration(seconds: 20));
    await utf8.decoder.bind(response).join();
    expect(response.statusCode, anyOf(403, 404));
  } finally {
    client.close(force: true);
  }
  expect(tester.takeException(), isNull);
  expect(ownerUid, isNotEmpty);
}

Future<void> _runContractDeletionDenialAcceptance(WidgetTester tester) async {
  const contractId = String.fromEnvironment('STAGING_HISTORY_CONTRACT_ID');
  expect(contractId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final contractRef = db.collection('Contracts').doc(contractId);
  final before = await contractRef.get(const GetOptions(source: Source.server));
  expect(before.exists, isTrue);
  expect(before.data()?['contract_status'], 'ENDED');

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết hợp đồng'), findsOneWidget);
  final deleteButton = find.byKey(const Key('ownerDeleteContractButton'));
  expect(deleteButton, findsOneWidget);
  await _reveal(tester, deleteButton);
  await tester.tap(deleteButton);
  await _pumpUntilFound(
    tester,
    find.text('Lưu trữ hợp đồng?'),
    timeout: const Duration(seconds: 25),
  );
  expect(find.text(contractId), findsAtLeastNWidgets(1));
  await tester.tap(find.text('Đóng').last);
  await tester.pumpAndSettle();

  await expectLater(contractRef.delete(), throwsA(_permissionDenied));
  final after = await contractRef.get(const GetOptions(source: Source.server));
  expect(after.exists, isTrue);
  expect(after.data()?['contract_status'], 'ENDED');
}

Future<void> _runContractDeletionAcceptance(WidgetTester tester) async {
  const contractId = String.fromEnvironment('STAGING_CONTRACT_LIFECYCLE_ID');
  const invoiceId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_INVOICE_ID',
  );
  expect(contractId, isNotEmpty);
  expect(invoiceId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final contractRef = db.collection('Contracts').doc(contractId);
  final beforeContract = await contractRef.get(
    const GetOptions(source: Source.server),
  );
  expect(beforeContract.exists, isTrue);
  expect(beforeContract.data()?['owner_id'], auth.currentUser!.uid);
  expect(
    beforeContract.data()?['contract_status'],
    anyOf('ENDED', 'EXPIRED', 'CANCELLED', 'TERMINATED'),
  );
  final invoiceRef = db.collection('Invoices').doc(invoiceId);
  final beforeInvoice = await invoiceRef.get(
    const GetOptions(source: Source.server),
  );
  expect(beforeInvoice.exists, isTrue);
  expect(beforeInvoice.data()?['owner_id'], auth.currentUser!.uid);
  expect(beforeInvoice.data()?['contract_id'], contractId);
  final beforeLock = await db
      .collection('ContractRoomLocks')
      .doc(beforeContract.data()?['room_id'] as String)
      .get(const GetOptions(source: Source.server));
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  late Map<String, dynamic> preview;
  try {
    final request = await client.getUrl(
      Uri.parse(
        '${FirebaseEnvironment.apiBaseUrl}/api/contracts/${Uri.encodeComponent(contractId)}/deletion-preview',
      ),
    );
    request.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer ${await auth.currentUser!.getIdToken(true)}',
    );
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200, reason: '$body');
    preview = body['data'] as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
  expect(preview['canDelete'], isTrue);
  expect(
    preview['action'],
    'ARCHIVED',
    reason: 'Fixture must contain contract history.',
  );

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final button = find.byKey(const Key('ownerDeleteContractButton'));
  if (button.evaluate().isEmpty) {
    final text = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .whereType<String>()
        .toList();
    fail(
      'Contract delete action not rendered for $contractId; visibleText=$text',
    );
  }
  expect(button, findsOneWidget);
  await _reveal(tester, button);
  await tester.tap(button);
  // The detail action shows an indeterminate loading indicator while the
  // deletion preview is fetched, so settle is not expected to become idle.
  await _pumpUntilFound(
    tester,
    find.text('Lưu trữ hợp đồng?'),
    timeout: const Duration(seconds: 25),
  );
  expect(
    find.byKey(const Key('confirmContractLifecycleButton')),
    findsOneWidget,
  );
  final reasonField = find.byKey(const Key('contractLifecycleReasonField'));
  await tester.tap(reasonField);
  await tester.enterText(
    reasonField,
    'Lưu trữ hợp đồng đã kết thúc sau khi đối chiếu nghĩa vụ.',
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('confirmContractLifecycleButton')));
  await _pumpUntilFound(
    tester,
    find.text('Đã lưu trữ hợp đồng, lịch sử vẫn được giữ.'),
    timeout: const Duration(seconds: 40),
  );
  await tester.pump(const Duration(milliseconds: 300));
  final afterContract = await contractRef.get(
    const GetOptions(source: Source.server),
  );
  expect(afterContract.exists, isTrue);
  expect(afterContract.data()?['archived'], isTrue);
  final afterInvoice = await invoiceRef.get(
    const GetOptions(source: Source.server),
  );
  expect(afterInvoice.exists, isTrue);
  expect(afterInvoice.data(), beforeInvoice.data());
  final afterLock = await beforeLock.reference.get(
    const GetOptions(source: Source.server),
  );
  expect(afterLock.data()?['contract_id'], beforeLock.data()?['contract_id']);
  expect(tester.takeException(), isNull);
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  required Duration timeout,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(
    finder,
    findsAtLeastNWidgets(1),
    reason: 'UI did not show the expected state within ${timeout.inSeconds}s.',
  );
}

void _expectNoUiException(WidgetTester tester, String phase) {
  final error = tester.takeException();
  if (error == null) return;
  final details = error is FlutterError
      ? error.diagnostics.map((node) => node.toStringDeep()).join('\n')
      : error.toString();
  final flexDetails = <String>[];
  for (final element in find.byType(Row).evaluate()) {
    final render = element.renderObject;
    if (render is! RenderFlex || !render.hasSize) continue;
    var right = 0.0;
    final children = <String>[];
    render.visitChildren((child) {
      if (child is! RenderBox || !child.hasSize) return;
      final data = child.parentData;
      if (data is FlexParentData) {
        right = right > data.offset.dx + child.size.width
            ? right
            : data.offset.dx + child.size.width;
        children.add('${child.runtimeType}:${child.size}');
      }
    });
    if (right > render.size.width + 1) {
      final textValues = <String>[];
      void collectText(Element node) {
        if (node.widget is Text) {
          final widget = node.widget as Text;
          textValues.add(widget.data ?? widget.textSpan?.toPlainText() ?? '');
        }
        node.visitChildElements(collectText);
      }

      collectText(element);
      flexDetails.add(
        'creator=${render.debugCreator} RenderFlex=${render.size} right=$right '
        'children=${children.join(',')} text=$textValues',
      );
    }
  }
  fail('$phase raised a Flutter UI error: $details; flex=$flexDetails');
}

Future<void> _runFormerTenantCrossTenantDenialAcceptance(
  WidgetTester tester,
  String formerTenantUid,
) async {
  const invoiceId = String.fromEnvironment(
    'STAGING_REPLACEMENT_INVOICE_ID',
    defaultValue: 'rfstg_room_cutover_post_202703',
  );
  const replacementProfileId = String.fromEnvironment(
    'STAGING_REPLACEMENT_TENANT_PROFILE_ID',
    defaultValue: 'rfstg_tenant_cutover_post',
  );
  const replacementUserId = String.fromEnvironment(
    'STAGING_REPLACEMENT_TENANT_USER_ID',
    defaultValue: 'rfstg_tenant_replacement_user_01',
  );
  const detailIds = String.fromEnvironment(
    'STAGING_REPLACEMENT_INVOICE_DETAIL_IDS',
    defaultValue:
        'rfstg_room_cutover_post_202703_0,rfstg_room_cutover_post_202703_ELECTRICITY,rfstg_room_cutover_post_202703_WATER',
  );
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final invoiceRef = db.collection('Invoices').doc(invoiceId);
  await expectLater(
    invoiceRef.get(const GetOptions(source: Source.server)),
    throwsA(_permissionDenied),
  );
  await expectLater(
    db
        .collection('Tenants')
        .doc(replacementProfileId)
        .get(const GetOptions(source: Source.server)),
    throwsA(_permissionDenied),
  );
  final details = detailIds.split(',').where((id) => id.isNotEmpty).toList();
  expect(details, isNotEmpty);
  for (final detailId in details) {
    await expectLater(
      db
          .collection('InvoiceDetails')
          .doc(detailId)
          .get(const GetOptions(source: Source.server)),
      throwsA(_permissionDenied),
    );
  }
  await expectLater(
    db
        .collection('InvoiceDetails')
        .where('tenant_user_id', isEqualTo: replacementUserId)
        .get(const GetOptions(source: Source.server)),
    throwsA(_permissionDenied),
  );
  final mapping = await db
      .collection('AuthUidMappings')
      .doc(formerTenantUid)
      .get();
  final ownUserId = mapping.data()?['user_document_id'];
  expect(ownUserId, isA<String>());
  const historicalContractId = 'rfstg_contract_cutover_pre';
  const historicalInvoiceId = 'rfstg_room_cutover_pre_202612';
  const historicalTenantId = 'rfstg_tenant_cutover_pre';
  final historicalProfile = await db
      .collection('Tenants')
      .doc(historicalTenantId)
      .get(const GetOptions(source: Source.server));
  expect(historicalProfile.exists, isTrue);
  expect(historicalProfile.data()?['user_id'], ownUserId);
  expect(historicalProfile.data()?['link_status'], 'LINKED');
  final linkedProfiles = await db
      .collection('Tenants')
      .where('user_id', isEqualTo: ownUserId)
      .where('link_status', isEqualTo: 'LINKED')
      .get(const GetOptions(source: Source.server));
  expect(
    linkedProfiles.docs.any((doc) => doc.id == historicalTenantId),
    isTrue,
  );
  expect(
    (await db
            .collection('Contracts')
            .doc(historicalContractId)
            .get(const GetOptions(source: Source.server)))
        .exists,
    isTrue,
  );
  final historicalInvoice = await db
      .collection('Invoices')
      .doc(historicalInvoiceId)
      .get(const GetOptions(source: Source.server));
  expect(historicalInvoice.exists, isTrue);
  expect(historicalInvoice.data()?['invoice_status'], 'PAID');
  final historicalInvoices = await db
      .collection('Invoices')
      .where('tenant_id', isEqualTo: historicalTenantId)
      .where('owner_id', isEqualTo: historicalProfile.data()?['owner_id'])
      .where('tenant_user_id', isEqualTo: ownUserId)
      .where(
        'invoice_status',
        whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID'],
      )
      .get(const GetOptions(source: Source.server));
  expect(
    historicalInvoices.docs.any((doc) => doc.id == historicalInvoiceId),
    isTrue,
  );
  for (final profile in linkedProfiles.docs) {
    for (final linkedUserId in <String?>[ownUserId as String, null]) {
      try {
        await db
            .collection('Invoices')
            .where('tenant_id', isEqualTo: profile.id)
            .where('owner_id', isEqualTo: profile.data()['owner_id'])
            .where('tenant_user_id', isEqualTo: linkedUserId)
            .where(
              'invoice_status',
              whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID'],
            )
            .get(const GetOptions(source: Source.server));
      } on FirebaseException catch (error) {
        fail(
          'Tenant invoice list query denied for profile ${profile.id}; '
          'linkedUser=${linkedUserId != null}; code=${error.code}.',
        );
      }
    }
  }
  final repositoryInvoices = await FirestoreTenantBillRepository(
    db,
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
  ).getInvoices(ownUserId as String);
  expect(
    repositoryInvoices.any((invoice) => invoice.id == historicalInvoiceId),
    isTrue,
  );

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.tenantBills));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Hóa đơn'), findsWidgets);
  expect(find.text(invoiceId), findsNothing);
  unawaited(
    navigator.pushNamed(
      AppRoutes.tenantBillDetail,
      arguments: historicalInvoiceId,
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  if (find.text('Chi tiết hóa đơn').evaluate().isEmpty) {
    final failureVisible = find
        .text('Không thể tải hóa đơn.')
        .evaluate()
        .isNotEmpty;
    final missingVisible = find
        .text('Hóa đơn này đã bị xóa hoặc được phát hành lại.')
        .evaluate()
        .isNotEmpty;
    fail(
      'Tenant app did not open its verified history invoice '
      '(loadFailure=$failureVisible, invoiceNotFound=$missingVisible).',
    );
  }
  expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
  expect(find.text('Đã thanh toán'), findsWidgets);
  navigator.pop();
  await tester.pumpAndSettle(const Duration(seconds: 1));
  unawaited(
    navigator.pushNamed(AppRoutes.tenantBillDetail, arguments: invoiceId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  for (var attempt = 0; attempt < 20; attempt++) {
    if (find
        .text('Hóa đơn này đã bị xóa hoặc được phát hành lại.')
        .evaluate()
        .isNotEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  expect(
    find.text('Hóa đơn này đã bị xóa hoặc được phát hành lại.'),
    findsOneWidget,
  );
  expect(tester.takeException(), isNull);
}

Matcher get _permissionDenied => isA<FirebaseException>().having(
  (error) => error.code,
  'code',
  'permission-denied',
);

Future<void> _runTenantNotificationDeletionAcceptance(
  WidgetTester tester,
  String tenantUid,
) async {
  const notificationId = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_ID',
  );
  const notificationTitle = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_TITLE',
  );
  expect(notificationId, isNotEmpty);
  expect(notificationTitle, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final mapping = await db.collection('AuthUidMappings').doc(tenantUid).get();
  final userId = mapping.data()?['user_document_id'];
  expect(userId, isA<String>());
  final before = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: userId)
      .get(const GetOptions(source: Source.server));
  expect(before.docs.any((doc) => doc.id == notificationId), isTrue);

  final notificationShortcut = find.text('Thông báo');
  await _reveal(tester, notificationShortcut);
  await tester.tap(notificationShortcut.last);
  await tester.pumpAndSettle(const Duration(seconds: 1));
  final title = find.text(notificationTitle);
  for (var attempt = 0; attempt < 20; attempt++) {
    if (title.evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  expect(title, findsOneWidget);
  await tester.longPress(title);
  await tester.pumpAndSettle();
  expect(find.text('1 đã chọn'), findsOneWidget);
  await tester.tap(find.byTooltip('Xóa đã chọn'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa thông báo đã chọn?'), findsOneWidget);
  expect(find.textContaining('Sẽ xóa 1 thông báo'), findsOneWidget);
  await tester.tap(find.text('Xóa').last);
  await tester.pumpAndSettle(const Duration(seconds: 1));
  var after = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: userId)
      .get(const GetOptions(source: Source.server));
  for (
    var attempt = 0;
    attempt < 20 && after.docs.any((doc) => doc.id == notificationId);
    attempt++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    after = await db
        .collection('Notifications')
        .where('recipient_user_id', isEqualTo: userId)
        .get(const GetOptions(source: Source.server));
  }
  expect(after.docs.any((doc) => doc.id == notificationId), isFalse);
}

Future<void> _runUnusedUtilityReadingDeletionAcceptance(
  WidgetTester tester,
) async {
  const propertyId = String.fromEnvironment('STAGING_UTILITY_PROPERTY_ID');
  const roomId = String.fromEnvironment('STAGING_UTILITY_ROOM_ID');
  const readingId = String.fromEnvironment('STAGING_UTILITY_READING_ID');
  expect(propertyId, isNotEmpty);
  expect(roomId, isNotEmpty);
  expect(readingId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final property = await db.collection('Properties').doc(propertyId).get();
  final room = await db.collection('Rooms').doc(roomId).get();
  final reading = await db.collection('UtilityReadings').doc(readingId).get();
  expect(property.exists, isTrue);
  expect(room.exists, isTrue);
  expect(reading.exists, isTrue);
  expect(
    property.data()?['owner_id'],
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).currentUser!.uid,
  );
  expect(room.data()?['property_id'], propertyId);
  expect(reading.data()?['room_id'], roomId);
  expect(reading.data()?['property_id'], propertyId);
  expect(reading.data()?['reading_status'], 'CONFIRMED');

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.roomDetails, arguments: roomId));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  await tester.tap(find.text('Lịch sử').last);
  await tester.pumpAndSettle();
  expect(find.text('Lịch sử phòng'), findsOneWidget);
  final deleteReading = find.text('Xóa điện');
  await _reveal(tester, deleteReading);
  await tester.tap(deleteReading);
  await tester.pumpAndSettle();
  expect(find.text('Xóa chỉ số chưa sử dụng?'), findsOneWidget);
  await tester.tap(find.text('Kiểm tra và xóa'));
  await tester.pumpAndSettle(const Duration(seconds: 3));

  final remaining = await db
      .collection('UtilityReadings')
      .where('room_id', isEqualTo: roomId)
      .where('property_id', isEqualTo: propertyId)
      .get(const GetOptions(source: Source.server));
  expect(remaining.docs.any((doc) => doc.id == readingId), isFalse);
  final lock = await db
      .collection('UtilityReadingLocks')
      .doc('${roomId}_ELECTRICITY')
      .get(const GetOptions(source: Source.server));
  expect(lock.exists, isFalse);
  expect(find.text('Đã xóa chỉ số chưa sử dụng.'), findsOneWidget);
}

Future<void> _runTenantRepairCancellationAcceptance(WidgetTester tester) async {
  const requestId = String.fromEnvironment('STAGING_MAINTENANCE_REQUEST_ID');
  expect(requestId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final requestRef = db.collection('MaintenanceRequests').doc(requestId);
  final before = await requestRef.get(const GetOptions(source: Source.server));
  expect(before.exists, isTrue);
  expect(before.data()?['request_status'], 'PENDING');
  expect(before.data()?['tenant_id'], isNotEmpty);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(
      AppRoutes.tenantMaintenanceDetail,
      arguments: requestId,
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết yêu cầu'), findsOneWidget);
  final cancel = find.text('Hủy yêu cầu');
  await _reveal(tester, cancel);
  await tester.tap(cancel);
  await tester.pumpAndSettle();
  expect(find.text('Hủy yêu cầu sửa chữa?'), findsOneWidget);
  await tester.tap(find.text('Hủy yêu cầu').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));
  expect(find.text('Đã hủy yêu cầu sửa chữa.'), findsOneWidget);
  final after = await requestRef.get(const GetOptions(source: Source.server));
  expect(after.get('request_status'), 'CANCELLED');
  expect(
    after.get('cancelled_by'),
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).currentUser!.uid,
  );
}

Future<void> _runUnusedServiceDeletionAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const serviceId = String.fromEnvironment('STAGING_UNUSED_SERVICE_ID');
  expect(serviceId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final service = await db.collection('Services').doc(serviceId).get();
  expect(service.exists, isTrue);
  expect(service.data()?['owner_id'], ownerUid);
  expect(service.data()?['service_status'], 'PAUSED');
  // The fixture builder allocates a fresh ID and creates only the service
  // document. Avoid broad client queries here: Rules intentionally do not let
  // an Owner scan AppliedServices/InvoiceDetails by a service selector alone.
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.serviceDetails, arguments: serviceId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết dịch vụ'), findsOneWidget);
  await tester.tap(find.byTooltip('Thao tác khác'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xóa hoặc lưu trữ dịch vụ').last);
  await tester.pumpAndSettle();
  expect(find.text('Xóa dịch vụ?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục'));
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final ownerServices = await db
      .collection('Services')
      .where('owner_id', isEqualTo: ownerUid)
      .get(const GetOptions(source: Source.server));
  expect(ownerServices.docs.any((doc) => doc.id == serviceId), isFalse);
  expect(find.text('Đã xóa dịch vụ.'), findsOneWidget);
}

Future<void> _runUnusedUtilityRateDeletionAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const propertyId = String.fromEnvironment('STAGING_RATE_PROPERTY_ID');
  const roomId = String.fromEnvironment('STAGING_RATE_ROOM_ID');
  const rateId = String.fromEnvironment('STAGING_RATE_ID');
  expect(propertyId, isNotEmpty);
  expect(roomId, isNotEmpty);
  expect(rateId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final property = await db.collection('Properties').doc(propertyId).get();
  final room = await db.collection('Rooms').doc(roomId).get();
  final rate = await db.collection('UtilityRates').doc(rateId).get();
  expect(property.data()?['owner_id'], ownerUid);
  expect(room.data()?['property_id'], propertyId);
  expect(rate.data()?['owner_id'], ownerUid);
  expect(rate.data()?['property_id'], propertyId);
  expect(rate.data()?['effective_to'], isNull);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: roomId,
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Thông tin'), findsWidgets);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final remove = find.byTooltip('Xóa hoặc kết thúc đơn giá');
  if (remove.evaluate().isEmpty) {
    final page = find.byType(InvoiceCreationPage);
    final rateState = page.evaluate().isEmpty
        ? null
        : tester.element(page.first).read<UtilityRateCubit>().state;
    final visibleTexts = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .whereType<String>()
        .toSet();
    fail(
      'Utility rate action not rendered; rateIds=${rateState?.rates.map((r) => r.id).toList()}, '
      'rateError=${rateState?.errorMessage}, texts=$visibleTexts',
    );
  }
  expect(remove, findsOneWidget);
  await tester.tap(remove);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc kết thúc đơn giá?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final rates = await db
      .collection('UtilityRates')
      .where('property_id', isEqualTo: propertyId)
      .get(const GetOptions(source: Source.server));
  expect(rates.docs.any((doc) => doc.id == rateId), isFalse);
  final lock = await db
      .collection('Properties')
      .doc(propertyId)
      .collection('UtilityRateLocks')
      .doc('ELECTRICITY')
      .get(const GetOptions(source: Source.server));
  expect(lock.exists, isFalse);
  expect(find.text('Đã xóa đơn giá chưa sử dụng.'), findsOneWidget);
}

Future<void> _runUsedUtilityRateArchiveAcceptance(WidgetTester tester) async {
  const propertyId = String.fromEnvironment('STAGING_USED_RATE_PROPERTY_ID');
  const roomId = String.fromEnvironment('STAGING_USED_RATE_ROOM_ID');
  const rateId = String.fromEnvironment('STAGING_USED_RATE_ID');
  const readingId = String.fromEnvironment('STAGING_USED_RATE_READING_ID');
  expect(propertyId, isNotEmpty);
  expect(roomId, isNotEmpty);
  expect(rateId, isNotEmpty);
  expect(readingId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final propertyRef = db.collection('Properties').doc(propertyId);
  final roomRef = db.collection('Rooms').doc(roomId);
  final rateRef = db.collection('UtilityRates').doc(rateId);
  final readingRef = db.collection('UtilityReadings').doc(readingId);
  final property = await propertyRef.get(
    const GetOptions(source: Source.server),
  );
  final room = await roomRef.get(const GetOptions(source: Source.server));
  final rate = await rateRef.get(const GetOptions(source: Source.server));
  final reading = await readingRef.get(const GetOptions(source: Source.server));
  expect(property.exists, isTrue);
  expect(room.data()?['property_id'], propertyId);
  expect(rate.data()?['property_id'], propertyId);
  expect(rate.data()?['effective_to'], isNull);
  expect(reading.data()?['utility_rate_id'], rateId);
  expect(reading.data()?['reading_status'], 'CONFIRMED');

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: roomId,
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Thông tin'), findsWidgets);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final remove = find.byTooltip('Xóa hoặc kết thúc đơn giá');
  if (remove.evaluate().isEmpty) {
    final page = find.byType(InvoiceCreationPage);
    final rateState = page.evaluate().isEmpty
        ? null
        : tester.element(page.first).read<UtilityRateCubit>().state;
    final visibleTexts = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .whereType<String>()
        .toSet();
    fail(
      'Used rate action not rendered; rateIds=${rateState?.rates.map((r) => r.id).toList()}, '
      'rateError=${rateState?.errorMessage}, texts=$visibleTexts',
    );
  }
  expect(remove, findsOneWidget);
  await tester.tap(remove);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc kết thúc đơn giá?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));

  final archived = await rateRef.get(const GetOptions(source: Source.server));
  expect(archived.exists, isTrue);
  expect(archived.data()?['effective_to'], isNotNull);
  expect(
    archived.data()?['updated_by'],
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).currentUser!.uid,
  );
  expect(
    (await readingRef.get(const GetOptions(source: Source.server))).exists,
    isTrue,
  );
  final lock = await propertyRef
      .collection('UtilityRateLocks')
      .doc('ELECTRICITY')
      .get(const GetOptions(source: Source.server));
  expect(lock.data()?['current_rate_id'], isNull);
  expect(lock.data()?['previous_rate_id'], rateId);
  expect(
    find.text('Đơn giá có lịch sử nên đã được giữ lại và kết thúc hiệu lực.'),
    findsOneWidget,
  );
}

Future<void> _runManagerInvitationRevocationAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final existing = await db
      .collection('ManagerInvitations')
      .where('owner_id', isEqualTo: ownerUid)
      .get(const GetOptions(source: Source.server));
  final fixture = existing.docs.where((doc) {
    final candidateEmail = doc.data()['email'];
    return candidateEmail is String &&
        candidateEmail.startsWith('rf.lifecycle.manager.') &&
        doc.data()['status'] == 'PENDING';
  }).firstOrNull;
  late String invitationId;
  if (fixture != null) {
    invitationId = fixture.id;
  } else {
    final email =
        'rf.lifecycle.manager.${DateTime.now().microsecondsSinceEpoch}@rentflow.invalid';
    unawaited(navigator.pushNamed(AppRoutes.managerForm));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), email);
    await tester.enterText(fields.at(1), 'Lifecycle Manager Fixture');
    await tester.enterText(fields.at(2), '0900000000');
    final propertyChoices = find.byType(CheckboxListTile);
    expect(propertyChoices, findsWidgets);
    await tester.tap(propertyChoices.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    expect(find.text('Thiết lập quyền hạn'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận phân công').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    final created = await db
        .collection('ManagerInvitations')
        .where('owner_id', isEqualTo: ownerUid)
        .where('email', isEqualTo: email)
        .get(const GetOptions(source: Source.server));
    expect(created.docs, hasLength(1));
    invitationId = created.docs.single.id;
  }
  if (find.text('Chi tiết quản lý viên').evaluate().isEmpty) {
    unawaited(
      navigator.pushNamed(AppRoutes.managerDetails, arguments: invitationId),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }
  expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
  final revoke = find.text('Thu hồi lời mời');
  await _reveal(tester, revoke);
  await tester.tap(revoke);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xác nhận').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final after = await db
      .collection('ManagerInvitations')
      .doc(invitationId)
      .get(const GetOptions(source: Source.server));
  expect(after.data()?['status'], 'REVOKED');
  for (var attempt = 0; attempt < 20; attempt++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (find.text('Thu hồi lời mời').evaluate().isEmpty) break;
  }
  expect(find.text('Thu hồi lời mời'), findsNothing);
  expect(find.text('Đã thu hồi'), findsWidgets);
}

Future<void> _runNotificationManagerSetupAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const managerEmail = 'manager.notification.rfstg@rentflow.invalid';
  const password = String.fromEnvironment(
    'STAGING_NOTIFICATION_MANAGER_PASSWORD',
  );
  expect(password, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final existing = await db
      .collection('ManagerAssignments')
      .where('owner_id', isEqualTo: ownerUid)
      .where('email', isEqualTo: managerEmail)
      .get(const GetOptions(source: Source.server));
  expect(
    existing.docs,
    isEmpty,
    reason:
        'The isolated test Manager must not overwrite an earlier assignment.',
  );

  final pendingInvitations = await db
      .collection('ManagerInvitations')
      .where('owner_id', isEqualTo: ownerUid)
      .where('email', isEqualTo: managerEmail)
      .where('status', isEqualTo: 'PENDING')
      .get(const GetOptions(source: Source.server));
  expect(pendingInvitations.docs.length, lessThanOrEqualTo(1));
  var code = pendingInvitations.docs.firstOrNull?.id;
  if (code == null) {
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(navigator.pushNamed(AppRoutes.managerForm));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), managerEmail);
    await tester.enterText(fields.at(1), 'Staging Notification Manager');
    await tester.enterText(fields.at(2), '0900000000');
    final propertyChoices = find.byType(CheckboxListTile);
    expect(propertyChoices, findsWidgets);
    await tester.tap(propertyChoices.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    expect(find.text('Thiết lập quyền hạn'), findsOneWidget);
    final maintenancePermission = find.ancestor(
      of: find.text('Xử lý yêu cầu sửa chữa'),
      matching: find.byType(SwitchListTile),
    );
    expect(maintenancePermission, findsOneWidget);
    await tester.tap(maintenancePermission);
    await tester.tap(find.text('Tiếp tục').last);
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận phân công'), findsWidgets);
    await tester.tap(find.text('Xác nhận phân công').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    final codeText = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((widget) => widget.data ?? '')
        .firstWhere((text) => text.startsWith('Mã kích hoạt:'));
    code = RegExp(r'[0-9a-f]{64}').firstMatch(codeText)?.group(0);
    expect(
      code,
      isNotNull,
      reason: 'Owner invitation did not show an activation code.',
    );
  }
  final invitation = await db
      .collection('ManagerInvitations')
      .doc(code!)
      .get(const GetOptions(source: Source.server));
  expect(invitation.data()?['email'], managerEmail);
  expect(invitation.data()?['status'], 'PENDING');
  expect(invitation.data()?['property_ids'], hasLength(1));
  expect(invitation.data()?['permissions'], ['maintenance']);

  final activationRepository = tester
      .element(find.text('Staging Owner!'))
      .read<ManagerActivationRepository>();
  await auth.signOut();
  await auth.signInWithEmailAndPassword(
    email: managerEmail,
    password: password,
  );
  await activationRepository.completeActivation(code);
  await auth.signInWithEmailAndPassword(
    email: managerEmail,
    password: password,
  );
  final assignment = await db
      .collection('ManagerAssignments')
      .doc(auth.currentUser!.uid)
      .get(const GetOptions(source: Source.server));
  expect(assignment.data()?['status'], 'ACTIVE');
  expect(assignment.data()?['owner_id'], ownerUid);
  expect(assignment.data()?['permissions'], ['maintenance']);
  expect((assignment.data()?['property_ids'] as List), hasLength(1));
}

Future<void> _runActiveManagerRevocationAcceptance(
  WidgetTester tester,
  String ownerUid, {
  required String managerEmail,
}) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final assignments = await db
      .collection('ManagerAssignments')
      .where('owner_id', isEqualTo: ownerUid)
      .where('email', isEqualTo: managerEmail)
      .get(const GetOptions(source: Source.server));
  expect(assignments.docs, hasLength(1));
  final assignment = assignments.docs.single;
  expect(assignment.data()['status'], 'ACTIVE');
  final propertyId = (assignment.data()['property_ids'] as List)
      .whereType<String>()
      .first;
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.managers));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text(managerEmail), findsOneWidget);
  await tester.tap(find.text(managerEmail));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
  final revoke = find.text('Thu hồi quyền truy cập');
  await _reveal(tester, revoke);
  await tester.tap(revoke);
  await tester.pumpAndSettle();
  expect(find.textContaining('Thu hồi quyền của'), findsOneWidget);
  await tester.tap(find.text('Xác nhận').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final after = await assignment.reference.get(
    const GetOptions(source: Source.server),
  );
  expect(after.data()?['status'], 'REVOKED');
  expect(find.textContaining('Quyền truy cập đã bị thu hồi.'), findsOneWidget);
  final details = find.text('Chi tiết quản lý viên');
  expect(details, findsOneWidget);
  // Leave the Manager's real Firebase account untouched. The separate
  // revoked-role acceptance signs in that account and verifies API + Rules.
  expect(propertyId, isNotEmpty);
  expect(navigator.mounted, isTrue);
}

Future<void> _setManagerNotificationScopeAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const managerEmail = 'manager.notification.rfstg@rentflow.invalid';
  const propertyId = 'rfstg_property_01';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final assignmentQuery = await db
      .collection('ManagerAssignments')
      .where('owner_id', isEqualTo: ownerUid)
      .where('email', isEqualTo: managerEmail)
      .get(const GetOptions(source: Source.server));
  expect(assignmentQuery.docs, hasLength(1));
  final assignment = assignmentQuery.docs.single;
  expect(assignment.data()['status'], 'ACTIVE');
  final property = await db
      .collection('Properties')
      .doc(propertyId)
      .get(const GetOptions(source: Source.server));
  expect(property.data()?['owner_id'], ownerUid);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.managers));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  await tester.tap(find.text(managerEmail));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
  await tester
      .element(find.text('Chi tiết quản lý viên'))
      .read<ManagerDetailCubit>()
      .setProperties({propertyId});
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final updated = await assignment.reference.get(
    const GetOptions(source: Source.server),
  );
  expect(updated.data()?['property_ids'], [propertyId]);
  expect(updated.data()?['permissions'], ['maintenance']);
}

Future<void> _grantManagerMaintenanceForAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const managerEmail = 'manager.acceptance.rfstg@rentflow.invalid';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final assignments = await db
      .collection('ManagerAssignments')
      .where('owner_id', isEqualTo: ownerUid)
      .where('email', isEqualTo: managerEmail)
      .get(const GetOptions(source: Source.server));
  expect(assignments.docs, hasLength(1));
  final assignment = assignments.docs.single;
  expect(assignment.data()['status'], 'ACTIVE');
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.managerDetails, arguments: assignment.id),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết quản lý viên'), findsOneWidget);
  await tester.tap(find.text('Chỉnh sửa quyền'));
  await tester.pumpAndSettle(const Duration(seconds: 1));
  expect(find.text('Thiết lập quyền hạn'), findsOneWidget);
  final maintenance = find.ancestor(
    of: find.text('Xử lý yêu cầu sửa chữa'),
    matching: find.byType(SwitchListTile),
  );
  expect(maintenance, findsOneWidget);
  final current = tester.widget<SwitchListTile>(maintenance).value;
  if (!current) await tester.tap(maintenance);
  await tester.tap(find.text('Lưu thay đổi').last);
  await tester.pumpAndSettle();
  expect(
    find.textContaining('Cập nhật quyền của quản lý viên?'),
    findsOneWidget,
  );
  await tester.tap(find.text('Xác nhận').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final updated = await assignment.reference.get(
    const GetOptions(source: Source.server),
  );
  expect(updated.data()?['status'], 'ACTIVE');
  expect((updated.data()?['permissions'] as List), contains('maintenance'));
}

Future<void> _runUnusedPropertyDeletionAcceptance(
  WidgetTester tester, {
  required String ownerUid,
}) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  const prefix = 'RFDel-';
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.houses));
  await tester.pumpAndSettle(const Duration(seconds: 2));

  // If an earlier run was interrupted, remove only its known empty test
  // properties through the authenticated lifecycle endpoint.
  final oldTestProperties = await db
      .collection('Properties')
      .where('owner_id', isEqualTo: ownerUid)
      .get();
  for (final doc in oldTestProperties.docs.where((doc) {
    final name = doc.data()['property_name'] as String? ?? '';
    return name.startsWith(prefix) ||
        name.startsWith('Staging deletion acceptance ');
  })) {
    final oldRooms = await db
        .collection('Rooms')
        .where('property_id', isEqualTo: doc.id)
        .get();
    for (final room in oldRooms.docs) {
      await _deleteStagingRoomThroughApi(room.id);
    }
    await _deleteStagingPropertyThroughApi(doc.id);
  }

  final name = '$prefix${DateTime.now().microsecondsSinceEpoch}';

  await tester.tap(find.text('Thêm nhà trọ'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(0), name);
  await tester.enterText(
    find.byType(TextFormField).at(1),
    'Staging lifecycle acceptance',
  );
  await tester.tap(find.text('Thêm nhà trọ').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));

  final created = await db
      .collection('Properties')
      .where('owner_id', isEqualTo: ownerUid)
      .where('property_name', isEqualTo: name)
      .get();
  expect(created.docs, hasLength(1));
  final propertyId = created.docs.single.id;
  final property = created.docs.single.data();
  expect(property['owner_id'], ownerUid);

  unawaited(navigator.pushNamed(AppRoutes.roomAdd, arguments: propertyId));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  await _enter(tester, 'Mã phòng', 'D-DELETE');
  await _enter(tester, 'Tầng', '1');
  await _enter(tester, 'Diện tích', '24');
  await _enter(tester, 'Giá thuê cơ bản', '3000000');
  final roomDropdowns = find.byType(DropdownButtonFormField<String>);
  expect(roomDropdowns, findsNWidgets(2));
  await tester.tap(roomDropdowns.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('AVAILABLE – Trống').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Thêm phòng').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final testRooms = await db
      .collection('Rooms')
      .where('property_id', isEqualTo: propertyId)
      .where('room_number', isEqualTo: 'D-DELETE')
      .get();
  expect(testRooms.docs, hasLength(1));
  final roomId = testRooms.docs.single.id;

  unawaited(navigator.pushNamed(AppRoutes.roomDetails, arguments: roomId));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final removeRoom = find.text('Xóa hoặc lưu trữ phòng');
  await _reveal(tester, removeRoom);
  await tester.tap(removeRoom);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc lưu trữ phòng?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục').last);
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final remainingRooms = await db
      .collection('Rooms')
      .where('property_id', isEqualTo: propertyId)
      .get();
  expect(remainingRooms.docs, isEmpty);

  unawaited(navigator.pushNamed(AppRoutes.houses));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  await tester.tap(find.byTooltip('Thao tác nhà trọ').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xóa nhà trọ').last);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc lưu trữ nhà trọ?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục'));
  await tester.pumpAndSettle(const Duration(seconds: 3));

  final remainingProperties = await db
      .collection('Properties')
      .where('owner_id', isEqualTo: ownerUid)
      .get();
  expect(remainingProperties.docs.any((doc) => doc.id == propertyId), isFalse);
  expect(find.text('Đã xóa nhà trọ chưa phát sinh lịch sử.'), findsOneWidget);
}

Future<void> _deleteStagingPropertyThroughApi(String propertyId) async {
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final token = await auth.currentUser!.getIdToken(true);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.deleteUrl(
      Uri.parse(
        '${FirebaseEnvironment.apiBaseUrl}/api/lifecycle/properties/'
        '${Uri.encodeComponent(propertyId)}',
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200, reason: '$body');
  } finally {
    client.close(force: true);
  }
}

Future<void> _deleteStagingRoomThroughApi(String roomId) async {
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final token = await auth.currentUser!.getIdToken(true);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.deleteUrl(
      Uri.parse(
        '${FirebaseEnvironment.apiBaseUrl}/api/lifecycle/rooms/'
        '${Uri.encodeComponent(roomId)}',
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200, reason: '$body');
  } finally {
    client.close(force: true);
  }
}

Future<void> _createReplacementTenantInvitation(WidgetTester tester) async {
  const contractId = 'jArQZNu5SfMT22Hody75';
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.text(contractId), findsAtLeastNWidgets(1));
  await tester.tap(find.text('Tạo mã liên kết tài khoản'));
  await tester.pumpAndSettle();
  expect(find.text('Liên kết tài khoản người thuê'), findsOneWidget);
  final invitationCode = tester
      .widget<SelectableText>(find.byType(SelectableText).first)
      .data;
  expect(invitationCode, isNotEmpty);
  await tester.tap(find.text('Đóng'));
  await tester.pumpAndSettle();
  final codeFile = File(
    '${Directory.systemTemp.path}/rentflow-staging-link-code',
  );
  await codeFile.writeAsString(invitationCode!, flush: true);
}

Future<void> _runTerminationPreviewRouterAcceptance(WidgetTester tester) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final ownerUid = FirebaseAuth.instanceFor(
    app: FirebaseEnvironment.app,
  ).currentUser!.uid;
  final ownedProperties = await db
      .collection('Properties')
      .where('owner_id', isEqualTo: ownerUid)
      .get();
  final roomPages = await Future.wait(
    ownedProperties.docs.map(
      (property) => db
          .collection('Rooms')
          .where('property_id', isEqualTo: property.id)
          .get(),
    ),
  );
  final roomIds = roomPages.expand((page) => page.docs.map((room) => room.id));
  final contractPages = await Future.wait(
    roomIds.map(
      (roomId) =>
          db.collection('Contracts').where('room_id', isEqualTo: roomId).get(),
    ),
  );
  final activeContracts = contractPages
      .expand((page) => page.docs)
      .where(
        (contract) =>
            contract.data()['owner_id'] == ownerUid &&
            contract.data()['contract_status'] == 'ACTIVE',
      )
      .toList(growable: false);
  expect(activeContracts, isNotEmpty);
  final contractId = activeContracts.first.id;
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 200));
  expect(find.text('Chi tiết hợp đồng'), findsOneWidget);

  final openButton = find.byKey(const Key('contractTerminationOpenButton'));
  expect(openButton, findsOneWidget);
  await _reveal(tester, openButton);
  await tester.tap(openButton);
  await tester.pump();

  final deadline = DateTime.now().add(const Duration(seconds: 35));
  final terminationPage = find.byType(ContractTerminationPage);
  while (DateTime.now().isBefore(deadline) &&
      (terminationPage.evaluate().isEmpty ||
          tester.element(terminationPage).read<ContractTerminationCubit>().state
              is ContractTerminationLoading)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pump();
  expect(
    terminationPage,
    findsOneWidget,
    reason:
        'summary=${FirebaseEnvironment.useContractBillingSummaries}; '
        'hybrid=${FirebaseEnvironment.useHybridBillingApi}; '
        'apiConfigured=${FirebaseEnvironment.apiBaseUrl.isNotEmpty}; '
        'guardMessage=${find.text('Thanh lý hợp đồng chưa khả dụng với cấu hình Backend hiện tại.').evaluate().isNotEmpty}; '
        'routeError=${find.text('Không mở được màn hình thanh lý. Vui lòng thử lại.').evaluate().isNotEmpty}',
  );
  final state = tester
      .element(terminationPage)
      .read<ContractTerminationCubit>()
      .state;
  expect(state, isA<ContractTerminationReady>(), reason: '$state');
  final terminationSection = find.text('Thông tin thanh lý');
  await _reveal(tester, terminationSection);
  expect(
    find.text('Lý do thanh lý'),
    findsOneWidget,
    reason: 'Route and termination-preview must load without submitting.',
  );
}

Future<void> _submitReplacementTenantInvitation(WidgetTester tester) async {
  const tenantEmail = String.fromEnvironment('STAGING_REPLACEMENT_EMAIL');
  const tenantPassword = String.fromEnvironment('STAGING_REPLACEMENT_PASSWORD');
  const invitationCode = String.fromEnvironment('STAGING_REPLACEMENT_CODE');
  expect(tenantEmail, isNotEmpty);
  expect(tenantPassword, isNotEmpty);
  expect(invitationCode, isNotEmpty);
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  await auth.signOut();
  final authCubit = tester
      .element(find.byType(Navigator).first)
      .read<AuthCubit>();
  await authCubit.signIn(tenantEmail, tenantPassword, UserRole.tenant);
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
  await tester.pumpAndSettle();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.tenantLink));
  await tester.pumpAndSettle();
  final codeInput = _field('Mã liên kết');
  await _reveal(tester, codeInput);
  await tester.enterText(codeInput, invitationCode);
  await tester.pumpAndSettle();
  final enteredCode =
      tester.widget<TextField>(codeInput).controller?.text ?? '';
  expect(enteredCode, isNotEmpty);
  final submitButton = find.widgetWithText(
    FilledButton,
    'Gửi yêu cầu liên kết',
  );
  expect(tester.widget<FilledButton>(submitButton).onPressed, isNotNull);
  await tester.tap(submitButton);
  await tester.pumpAndSettle();
  if (find.textContaining('Đã gửi yêu cầu').evaluate().isEmpty &&
      find.textContaining('Tài khoản đã liên kết').evaluate().isEmpty) {
    final visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    fail('Tenant link request was not accepted by Staging UI: $visibleText');
  }
  expect(auth.currentUser?.email, tenantEmail);
}

Future<void> _approveReplacementTenantInvitation(WidgetTester tester) async {
  const contractId = 'jArQZNu5SfMT22Hody75';
  const tenantEmail = String.fromEnvironment('STAGING_REPLACEMENT_EMAIL');
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xem yêu cầu'));
  await tester.pumpAndSettle();
  expect(find.text('Yêu cầu liên kết'), findsOneWidget);
  final claimedInvite = find.text('Lời mời · CLAIMED');
  await tester.tap(claimedInvite);
  await tester.pumpAndSettle();
  expect(find.text(tenantEmail), findsOneWidget);
  await tester.tap(find.byTooltip('Phê duyệt').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Phê duyệt liên kết'));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
  await tester.pumpAndSettle();

  final linkedTenant = await db
      .collection('Tenants')
      .doc('arb6ZHqA4swYqJ5JPJOX')
      .get();
  expect(linkedTenant.data()?['link_status'], 'LINKED');
  expect(linkedTenant.data()?['user_id'], 'rfstg_tenant_replacement_user_01');
  expect(auth.currentUser?.email, 'owner.rfstg@rentflow.invalid');
}

Future<void> _runReplacementInvoiceIssueAcceptance(WidgetTester tester) async {
  const tenantId = 'arb6ZHqA4swYqJ5JPJOX';
  const roomId = 'rfstg_room_paid';
  const propertyId = 'rfstg_property_01';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final invoiceRef = db.collection('Invoices').doc('rfstg_room_paid_202702');
  var invoice = await invoiceRef.get();
  if (!invoice.exists) {
    unawaited(
      navigator.pushNamed(
        AppRoutes.billCreate,
        arguments: const InvoiceCreationRouteArguments(
          propertyId: propertyId,
          roomId: roomId,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final periodButton = find.textContaining('Kỳ thanh toán:');
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (periodButton.evaluate().isNotEmpty) break;
    }
    if (periodButton.evaluate().isEmpty) {
      final visible = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      fail('Owner invoice route did not load: $visible');
    }
    await tester.tap(periodButton);
    await tester.pumpAndSettle();
    final nextMonth = find.byTooltip('Next month');
    expect(nextMonth, findsOneWidget);
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await _tapContinue(tester);
    final modes = find.byType(DropdownButtonFormField<Object>);
    expect(modes, findsNWidgets(2));
    await tester.tap(modes.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cố định theo phòng').last);
    await tester.pumpAndSettle();
    final waterMode = find.byType(DropdownButtonFormField<Object>).last;
    await tester.tap(waterMode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cố định theo phòng').last);
    await tester.pumpAndSettle();
    final fixedPrices = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Mức phí cố định (đ/phòng/tháng)',
    );
    expect(fixedPrices, findsNWidgets(2));
    await _reveal(tester, fixedPrices.first);
    await tester.enterText(fixedPrices.first, '95000');
    await tester.pumpAndSettle();
    await _reveal(tester, fixedPrices.last);
    await tester.enterText(fixedPrices.last, '45000');
    await tester.pumpAndSettle();
    await _tapContinue(tester);
    await _tapContinue(tester);
    final issue = find.byKey(const ValueKey('invoice_creation_issue_button'));
    expect(issue, findsOneWidget);
    await _reveal(tester, issue);
    await tester.tap(issue);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 150; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find
          .byKey(const ValueKey('invoice_creation_issue_button'))
          .evaluate()
          .isEmpty) {
        break;
      }
    }

    invoice = await invoiceRef.get();
  }
  expect(invoice.exists, isTrue);
  final invoiceData = invoice.data()!;
  expect(invoiceData['tenant_id'], tenantId);
  expect(invoiceData['owner_id'], 'YNNawrPtISdXrtgzPdlSe6Qebs23');
  expect(
    invoiceData['created_by'],
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app).currentUser!.uid,
  );
  expect(invoiceData['tenant_user_id'], 'rfstg_tenant_replacement_user_01');
  expect(invoiceData['total_amount'], 6640000);
  expect(invoiceData['billing_period'], '02/2027');

  if (invoiceData['invoice_status'] != 'PAID') {
    unawaited(
      navigator.pushNamed(AppRoutes.billDetails, arguments: invoice.id),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    await _recordPaymentThroughUi(
      tester,
      invoice.id,
      invoiceData['total_amount'] as int,
    );
  }
}

Future<void> _runRoomReplacementPeriodInvoiceAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  // Staging fixture rfstg_room_paid has an older paid December invoice and a
  // replacement ACTIVE contract that began later in December. It reproduces
  // the P301 overlap without changing any Production data.
  const propertyId = 'rfstg_property_01';
  const roomId = 'rfstg_room_paid';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final now = DateTime.now();
  final period = '${now.month.toString().padLeft(2, '0')}/${now.year}';
  expect(
    period,
    '12/2026',
    reason: 'This preexisting staging fixture is for December 2026.',
  );

  final lock = await db
      .collection('ContractRoomLocks')
      .doc(roomId)
      .get(const GetOptions(source: Source.server));
  final contractId = lock.data()?['contract_id'] as String?;
  if (contractId == null || contractId.isEmpty) {
    fail('Staging P301-equivalent room has no active contract lock.');
  }
  final contract = await db
      .collection('Contracts')
      .doc(contractId)
      .get(const GetOptions(source: Source.server));
  expect(contract.data()?['owner_id'], ownerUid);
  expect(contract.data()?['property_id'], propertyId);
  expect(contract.data()?['room_id'], roomId);
  expect(contract.data()?['contract_status'], 'ACTIVE');
  final olderInvoices = await db
      .collection('Invoices')
      .where('owner_id', isEqualTo: ownerUid)
      .where('property_id', isEqualTo: propertyId)
      .where('room_id', isEqualTo: roomId)
      .get(const GetOptions(source: Source.server));
  final priorPeriodInvoice = olderInvoices.docs.where(
    (doc) =>
        doc.data()['billing_period'] == period &&
        doc.data()['contract_id'] != contractId,
  );
  expect(priorPeriodInvoice, isNotEmpty);
  expect(priorPeriodInvoice.first.data()['invoice_status'], 'PAID');
  expect(
    olderInvoices.docs.any(
      (doc) =>
          doc.data()['billing_period'] == period &&
          doc.data()['contract_id'] == contractId,
    ),
    isFalse,
    reason: 'The active replacement contract has no invoice in this period.',
  );

  final invoiceId =
      '${roomId}_${now.year}${now.month.toString().padLeft(2, '0')}_$contractId';

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.pushNamed(
      AppRoutes.billCreate,
      arguments: const InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: roomId,
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 1));
  final periodLabel = find.text('12/2026');
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (periodLabel.evaluate().isNotEmpty) break;
  }
  if (periodLabel.evaluate().isEmpty) {
    final visible = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    fail('P301-equivalent invoice route did not load: $visible');
  }
  expect(find.text('D02'), findsOneWidget);
  expect(find.textContaining('Giá thuê gốc theo hợp đồng'), findsOneWidget);
  expect(find.text('6.500.000 đ/tháng'), findsOneWidget);

  await _tapContinue(tester);
  final modes = find.byType(DropdownButtonFormField<Object>);
  expect(modes, findsNWidgets(2));
  await tester.tap(modes.first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cố định theo phòng').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<Object>).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cố định theo phòng').last);
  await tester.pumpAndSettle();
  final fixedPrices = find.byWidgetPredicate(
    (widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Mức phí cố định (đ/phòng/tháng)',
  );
  expect(fixedPrices, findsNWidgets(2));
  await _reveal(tester, fixedPrices.first);
  await tester.enterText(fixedPrices.first, '1');
  await _reveal(tester, fixedPrices.last);
  await tester.enterText(fixedPrices.last, '1');
  await _tapContinue(tester);
  await _tapContinue(tester);
  final issue = find.byKey(const ValueKey('invoice_creation_issue_button'));
  expect(issue, findsOneWidget);
  await _reveal(tester, issue);
  await tester.tap(issue);
  await tester.pumpAndSettle(const Duration(seconds: 1));
  for (var attempt = 0; attempt < 150; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find
        .byKey(const ValueKey('invoice_creation_issue_button'))
        .evaluate()
        .isEmpty) {
      break;
    }
  }
  if (find
      .byKey(const ValueKey('invoice_creation_issue_button'))
      .evaluate()
      .isNotEmpty) {
    final visible = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    fail('P301-equivalent invoice did not finish issuing: $visible');
  }

  final issued = await db
      .collection('Invoices')
      .doc(invoiceId)
      .get(const GetOptions(source: Source.server));
  expect(
    issued.exists,
    isTrue,
    reason: 'Invoice must be committed through the hosted Backend.',
  );
  expect(issued.data()?['contract_id'], contractId);
  expect(issued.data()?['billing_period'], period);
  expect(issued.data()?['invoice_status'], 'UNPAID');
  final unchangedPrior = await priorPeriodInvoice.first.reference.get(
    const GetOptions(source: Source.server),
  );
  expect(unchangedPrior.data()?['invoice_status'], 'PAID');
  expect(unchangedPrior.data()?['contract_id'], isNot(contractId));
  expect(
    (await db
            .collection('InvoiceDetails')
            .where('invoice_id', isEqualTo: invoiceId)
            .get(const GetOptions(source: Source.server)))
        .docs,
    isNotEmpty,
  );
  expect(tester.takeException(), isNull);
}

Future<void> _recordPaymentThroughUi(
  WidgetTester tester,
  String invoiceId,
  int total,
) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  var invoice = await db.collection('Invoices').doc(invoiceId).get();
  var remaining = (invoice.data()?['remaining_amount'] as num).toInt();
  final partialAmount = remaining ~/ 2;
  final paymentButton = find.text('Xác nhận thanh toán');
  await _reveal(tester, paymentButton);
  await tester.tap(paymentButton);
  await tester.pumpAndSettle();
  final amountField = _field('Số tiền đã nhận (đ)');
  await _reveal(tester, amountField);
  await tester.enterText(amountField, '$partialAmount');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xác nhận đã nhận tiền'));
  await _waitForPaymentDialogToClose(tester);
  invoice = await db.collection('Invoices').doc(invoiceId).get();
  remaining = (invoice.data()?['remaining_amount'] as num).toInt();
  expect(invoice.data()?['invoice_status'], 'PARTIALLY_PAID');
  expect(remaining, total - partialAmount);

  await _reveal(tester, paymentButton);
  await tester.tap(paymentButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xác nhận đã nhận tiền'));
  await _waitForPaymentDialogToClose(tester);
  invoice = await db.collection('Invoices').doc(invoiceId).get();
  expect(invoice.data()?['invoice_status'], 'PAID');
  expect(invoice.data()?['remaining_amount'], 0);
  final payments = await db
      .collection('PaymentTransactions')
      .where('invoice_id', isEqualTo: invoiceId)
      .get();
  expect(payments.docs, hasLength(2));
}

Future<void> _runReplacementTenantReadAcceptance(
  WidgetTester tester,
  String tenantUid,
) async {
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final mapping = await db.collection('AuthUidMappings').doc(tenantUid).get();
  final userDocumentId = mapping.data()?['user_document_id'] as String?;
  expect(userDocumentId, 'rfstg_tenant_replacement_user_01');
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.tenantContract));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.textContaining('jArQZNu5SfMT22Hody75'), findsOneWidget);
  final repositoryInvoices = await FirestoreTenantBillRepository(
    db,
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
  ).getInvoices(userDocumentId!);
  final replacementInvoice = repositoryInvoices.singleWhere(
    (invoice) => invoice.period.month == 2 && invoice.paidAmount == 6640000,
    orElse: () => fail('Replacement tenant invoice was not visible.'),
  );
  expect(replacementInvoice.period.month, 2);
  expect(replacementInvoice.paidAmount, 6640000);
  const postCutoverInvoiceId = String.fromEnvironment(
    'STAGING_REPLACEMENT_INVOICE_ID',
    defaultValue: 'rfstg_room_cutover_post_202703',
  );
  final postCutoverInvoice = repositoryInvoices.singleWhere(
    (invoice) => invoice.id == postCutoverInvoiceId,
    orElse: () =>
        fail('Post-cutover invoice was not visible to replacement Tenant.'),
  );
  expect(postCutoverInvoice.period.month, 3);
  expect(postCutoverInvoice.paidAmount, 6575000);
  expect(postCutoverInvoice.status, TenantBillStatus.paid);
  var deniedOldTenantProfile = false;
  try {
    await db.collection('Tenants').doc('rfstg_tenant_profile_01').get();
  } on FirebaseException catch (error) {
    deniedOldTenantProfile = error.code == 'permission-denied';
  }
  expect(deniedOldTenantProfile, isTrue);
  unawaited(navigator.pushNamed(AppRoutes.tenantBills));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.text('Hóa đơn tháng 02/2027'), findsAtLeastNWidgets(1));
  expect(find.text('Hóa đơn tháng 03/2027'), findsAtLeastNWidgets(1));
  expect(find.textContaining('Đã thanh toán ('), findsOneWidget);
  final context = tester.element(find.text('Hóa đơn tháng 02/2027').first);
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TenantNotificationsPage()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.text('Hóa đơn mới'), findsAtLeastNWidgets(1));
  expect(find.text('Đã xác nhận thanh toán'), findsAtLeastNWidgets(1));
}

Future<void> _runArchivedContractHistoryAcceptance(
  WidgetTester tester,
  String tenantUid,
) async {
  const historicalContractId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_ID',
  );
  const historicalInvoiceId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_INVOICE_ID',
  );
  const activeContractId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_ACTIVE_ID',
  );
  const replacementTenantId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_REPLACEMENT_TENANT_ID',
  );
  const invoiceDetailId = String.fromEnvironment(
    'STAGING_CONTRACT_LIFECYCLE_INVOICE_DETAIL_ID',
  );
  for (final id in [
    historicalContractId,
    historicalInvoiceId,
    activeContractId,
    replacementTenantId,
    invoiceDetailId,
  ]) {
    expect(id, isNotEmpty);
  }
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final mapping = await db
      .collection('AuthUidMappings')
      .doc(tenantUid)
      .get(const GetOptions(source: Source.server));
  expect(
    mapping.data()?['user_document_id'],
    'rfstg_tenant_replacement_user_01',
  );
  final historical = await db
      .collection('Contracts')
      .doc(historicalContractId)
      .get(const GetOptions(source: Source.server));
  final invoice = await db
      .collection('Invoices')
      .doc(historicalInvoiceId)
      .get(const GetOptions(source: Source.server));
  final detail = await db
      .collection('InvoiceDetails')
      .doc(invoiceDetailId)
      .get(const GetOptions(source: Source.server));
  expect(historical.exists, isTrue);
  expect(historical.data()?['archived'], isTrue);
  expect(invoice.exists, isTrue);
  expect(detail.exists, isTrue);

  for (final path in [
    'Contracts/$activeContractId',
    'Tenants/$replacementTenantId',
  ]) {
    var denied = false;
    try {
      await db.doc(path).get(const GetOptions(source: Source.server));
    } on FirebaseException catch (error) {
      denied = error.code == 'permission-denied';
    }
    expect(denied, isTrue, reason: 'Former Tenant unexpectedly read $path.');
  }

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.tenantContract));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.textContaining(historicalContractId), findsAtLeastNWidgets(1));
  expect(tester.takeException(), isNull);
}

Future<void> _tapContinue(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('invoice_creation_continue_button'));
  await _reveal(tester, button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _runManagerBillingAcceptance(WidgetTester tester) async {
  const managerEmail = String.fromEnvironment('STAGING_MANAGER_EMAIL');
  const managerPassword = String.fromEnvironment('STAGING_MANAGER_PASSWORD');
  final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
  if (auth.currentUser?.email != 'manager.acceptance.rfstg@rentflow.invalid') {
    expect(managerEmail, isNotEmpty);
    expect(managerPassword, isNotEmpty);
    await auth.signOut();
    final authCubit = tester
        .element(find.byType(Navigator).first)
        .read<AuthCubit>();
    await authCubit.signIn(managerEmail, managerPassword, UserRole.manager);
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pumpAndSettle();
  }
  expect(auth.currentUser?.email, 'manager.acceptance.rfstg@rentflow.invalid');

  const invoiceId = String.fromEnvironment(
    'STAGING_MANAGER_INVOICE_ID',
    defaultValue: 'rfstg_room_unpaid_202703',
  );
  const roomId = String.fromEnvironment(
    'STAGING_MANAGER_ROOM_ID',
    defaultValue: 'rfstg_room_unpaid',
  );
  const propertyId = 'rfstg_property_01';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  // Probe the catalog's Firestore reads separately so a Rules denial names
  // the exact collection/query instead of surfacing as a generic wizard error.
  await _probeManagerRead(
    'Properties/$propertyId',
    () => db.collection('Properties').doc(propertyId).get(),
  );
  await _probeManagerRead(
    'Rooms property query',
    () => db
        .collection('Rooms')
        .where('property_id', isEqualTo: propertyId)
        .get(),
  );
  final applications =
      await _probeManagerRead(
            'AppliedServices property query',
            () => db
                .collection('AppliedServices')
                .where('property_id', isEqualTo: propertyId)
                .get(),
          )
          as QuerySnapshot<Map<String, dynamic>>;
  for (final serviceId
      in applications.docs
          .map((doc) => doc.data()['service_id'])
          .whereType<String>()
          .toSet()) {
    await _probeManagerRead(
      'Services/$serviceId',
      () => db.collection('Services').doc(serviceId).get(),
    );
    await _probeManagerRead(
      'AppliedServices service query $serviceId',
      () => db
          .collection('AppliedServices')
          .where('service_id', isEqualTo: serviceId)
          .where('property_id', isEqualTo: propertyId)
          .get(),
    );
  }
  await _probeManagerRead(
    'UtilityRates property query',
    () => db
        .collection('UtilityRates')
        .where('property_id', isEqualTo: propertyId)
        .get(),
  );
  final allRooms = await db
      .collection('Rooms')
      .where('property_id', isEqualTo: propertyId)
      .get();
  for (final room in allRooms.docs) {
    final id = room.id;
    final contracts =
        await _probeManagerRead(
              'Contracts room query $id',
              () => db
                  .collection('Contracts')
                  .where('room_id', isEqualTo: id)
                  .where('owner_id', isEqualTo: 'YNNawrPtISdXrtgzPdlSe6Qebs23')
                  .where('property_id', isEqualTo: propertyId)
                  .where('contract_status', whereIn: const ['ACTIVE', 'ENDED'])
                  .get(),
            )
            as QuerySnapshot<Map<String, dynamic>>;
    for (final contract in contracts.docs) {
      final tenantId = contract.data()['tenant_id'];
      if (tenantId is String && tenantId.isNotEmpty) {
        await _probeManagerRead(
          'Tenants/$tenantId for contract ${contract.id}',
          () => db.collection('Tenants').doc(tenantId).get(),
        );
      }
    }
    await _probeManagerRead(
      'UtilityReadings query $id',
      () => db
          .collection('UtilityReadings')
          .where('room_id', isEqualTo: id)
          .where('property_id', isEqualTo: propertyId)
          .get(),
    );
    await _probeManagerRead(
      'Invoices query $id',
      () => db
          .collection('Invoices')
          .where('owner_id', isEqualTo: 'YNNawrPtISdXrtgzPdlSe6Qebs23')
          .where('property_id', isEqualTo: propertyId)
          .where('room_id', isEqualTo: id)
          .where(
            'invoice_status',
            whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
          )
          .get(),
    );
  }
  await _probeManagerRead(
    'UtilityReadings room/property query',
    () => db
        .collection('UtilityReadings')
        .where('room_id', isEqualTo: roomId)
        .where('property_id', isEqualTo: propertyId)
        .get(),
  );
  await _probeManagerRead(
    'Contracts room/owner/property/status query',
    () => db
        .collection('Contracts')
        .where('room_id', isEqualTo: roomId)
        .where('owner_id', isEqualTo: 'YNNawrPtISdXrtgzPdlSe6Qebs23')
        .where('property_id', isEqualTo: propertyId)
        .where('contract_status', whereIn: const ['ACTIVE', 'ENDED'])
        .get(),
  );
  await _probeManagerRead(
    'Invoices issued status query',
    () => db
        .collection('Invoices')
        .where('owner_id', isEqualTo: 'YNNawrPtISdXrtgzPdlSe6Qebs23')
        .where('property_id', isEqualTo: propertyId)
        .where('room_id', isEqualTo: roomId)
        .where(
          'invoice_status',
          whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'],
        )
        .get(),
  );
  final invoiceRef = db.collection('Invoices').doc(invoiceId);
  DocumentSnapshot<Map<String, dynamic>>? invoice;
  try {
    invoice = await invoiceRef.get();
  } on FirebaseException catch (error) {
    if (error.code != 'permission-denied') rethrow;
  }
  if (invoice?.exists != true) {
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      navigator.pushNamed(
        AppRoutes.managerBillCreate,
        arguments: const InvoiceCreationRouteArguments(
          propertyId: propertyId,
          roomId: roomId,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final periodButton = find.text('Kỳ thanh toán');
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (periodButton.evaluate().isNotEmpty) break;
    }
    if (periodButton.evaluate().isEmpty) {
      final visible = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      fail('Manager invoice route did not load: $visible');
    }
    await tester.tap(periodButton);
    await tester.pumpAndSettle();
    final nextMonth = find.byTooltip('Next month');
    expect(nextMonth, findsOneWidget);
    for (var month = 0; month < 3; month++) {
      await tester.tap(nextMonth);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _tapContinue(tester);
    final utilityModes = find.byType(DropdownButtonFormField<Object>);
    expect(utilityModes, findsNWidgets(2));
    await tester.tap(utilityModes.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cố định theo phòng').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<Object>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cố định theo phòng').last);
    await tester.pumpAndSettle();
    final fixedPrices = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Mức phí cố định (đ/phòng/tháng)',
    );
    expect(fixedPrices, findsNWidgets(2));
    await _reveal(tester, fixedPrices.first);
    await tester.enterText(fixedPrices.first, '50000');
    await tester.pumpAndSettle();
    await _reveal(tester, fixedPrices.last);
    await tester.enterText(fixedPrices.last, '25000');
    await tester.pumpAndSettle();
    await _tapContinue(tester);
    await _tapContinue(tester);
    final issue = find.byKey(const ValueKey('invoice_creation_issue_button'));
    expect(issue, findsOneWidget);
    await _reveal(tester, issue);
    await tester.tap(issue);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 150; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find
          .byKey(const ValueKey('invoice_creation_issue_button'))
          .evaluate()
          .isEmpty) {
        break;
      }
    }
    if (find
        .byKey(const ValueKey('invoice_creation_issue_button'))
        .evaluate()
        .isNotEmpty) {
      final visible = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      final pageCubit = tester
          .element(find.byType(InvoiceCreationPage))
          .read<InvoiceCreationCubit>();
      fail(
        'Manager invoice issue did not complete: error=${pageCubit.state.errorMessage}; text=$visible',
      );
    }
    invoice = await invoiceRef.get();
  }
  expect(invoice?.exists, isTrue);
  final issuedInvoice = invoice!;
  final data = issuedInvoice.data()!;
  expect(data['invoice_status'], 'UNPAID');
  expect(data['billing_period'], '03/2027');
  expect(data['owner_id'], 'YNNawrPtISdXrtgzPdlSe6Qebs23');
  expect(data['created_by'], 'rfstg_acceptance_manager_01');
  expect(data['total_amount'], 6575000);

  var sdkDeleteDenied = false;
  try {
    await invoiceRef.delete();
  } on FirebaseException catch (error) {
    sdkDeleteDenied = error.code == 'permission-denied';
  }
  expect(sdkDeleteDenied, isTrue);
  final idToken = await auth.currentUser!.getIdToken(true);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.deleteUrl(
      Uri.parse(
        '${FirebaseEnvironment.apiBaseUrl}/api/billing/invoices/$invoiceId',
      ),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
    final response = await request.close().timeout(const Duration(seconds: 20));
    await response.drain<void>();
    expect(response.statusCode, 403);
  } finally {
    client.close(force: true);
  }
  expect((await invoiceRef.get()).exists, isTrue);
}

Future<void> _runOwnerInvoiceDeletionAcceptance(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  const roomId = String.fromEnvironment(
    'STAGING_INVOICE_DELETE_ROOM_ID',
    defaultValue: 'rfstg_room_paid',
  );
  const propertyId = String.fromEnvironment(
    'STAGING_INVOICE_DELETE_PROPERTY_ID',
    defaultValue: 'rfstg_property_01',
  );
  unawaited(
    navigator.pushNamed(
      AppRoutes.billCreate,
      arguments: const InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: roomId,
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(seconds: 1));
  // A room-scoped route renders an inline "Kỳ thanh toán" row; the unscoped
  // route renders a button whose label starts with "Kỳ thanh toán:". Accept
  // both existing UI variants so the acceptance waits for the real wizard,
  // not for a label that is absent when AppRouter preselects a room.
  final inlinePeriod = find.text('Kỳ thanh toán');
  final unscopedPeriod = find.textContaining('Kỳ thanh toán:');
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (inlinePeriod.evaluate().isNotEmpty ||
        unscopedPeriod.evaluate().isNotEmpty) {
      break;
    }
  }
  if (inlinePeriod.evaluate().isEmpty && unscopedPeriod.evaluate().isEmpty) {
    final page = find.byType(InvoiceCreationPage);
    if (page.evaluate().isEmpty) {
      fail('Không mở được wizard tạo hóa đơn từ AppRouter.');
    }
    final loadError = tester
        .element(page)
        .read<InvoiceCreationCubit>()
        .state
        .errorMessage;
    fail(loadError ?? 'Wizard tạo hóa đơn chưa tải xong dữ liệu sau 10 giây.');
  }
  _expectNoUiException(tester, 'Invoice wizard initial layout');
  final pageCubit = tester
      .element(find.byType(InvoiceCreationPage))
      .read<InvoiceCreationCubit>();
  final loadedCatalog = pageCubit.state.catalog!;
  final matchingRoom = loadedCatalog.rooms
      .where((item) => item.room.id == roomId)
      .toList(growable: false);
  expect(matchingRoom, hasLength(1));
  final contract = matchingRoom.single.contract!;
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final ownerUid = FirebaseAuth.instanceFor(
    app: FirebaseEnvironment.app,
  ).currentUser!.uid;
  final existingInvoices = await db
      .collection('Invoices')
      .where('owner_id', isEqualTo: ownerUid)
      .where('property_id', isEqualTo: propertyId)
      .where('room_id', isEqualTo: roomId)
      .get();
  final billedPeriods = existingInvoices.docs
      .where((doc) => doc.data()['contract_id'] == contract.id)
      .map((doc) => doc.data()['billing_period'])
      .whereType<String>()
      .toSet();
  final currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? chosenPeriod;
  var monthOffset = 0;
  for (var offset = 0; offset < 24; offset++) {
    final candidate = DateTime(currentMonth.year, currentMonth.month + offset);
    final candidateEnd = DateTime(candidate.year, candidate.month + 1, 0);
    final label =
        '${candidate.month.toString().padLeft(2, '0')}/${candidate.year}';
    if (!candidate.isAfter(contract.endDate) &&
        !candidateEnd.isBefore(contract.startDate) &&
        !billedPeriods.contains(label)) {
      chosenPeriod = candidate;
      monthOffset = offset;
      break;
    }
  }
  expect(
    chosenPeriod,
    isNotNull,
    reason:
        'Staging contract ${contract.id} has no unused billing period in the '
        'next 24 months; start=${contract.startDate.toIso8601String()}, '
        'end=${contract.endDate.toIso8601String()}, '
        'billedPeriods=${billedPeriods.join(',')}.',
  );
  final invoiceId =
      '${roomId}_${chosenPeriod!.year}${chosenPeriod.month.toString().padLeft(2, '0')}_${contract.id}';
  final periodButton = inlinePeriod.evaluate().isNotEmpty
      ? inlinePeriod
      : unscopedPeriod;
  if (monthOffset > 0) {
    await tester.tap(periodButton.first);
    await tester.pumpAndSettle();
    final nextMonth = find.byTooltip('Next month');
    expect(nextMonth, findsOneWidget);
    for (var month = 0; month < monthOffset; month++) {
      await tester.tap(nextMonth);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  await _tapContinue(tester);
  final meterModes = find.byType(DropdownButtonFormField<Object>);
  expect(meterModes, findsNWidgets(2));
  for (final modeField in [meterModes.first, meterModes.last]) {
    await tester.tap(modeField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cố định theo phòng').last);
    await tester.pumpAndSettle();
  }
  final fixedPrices = find.byWidgetPredicate(
    (widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Mức phí cố định (đ/phòng/tháng)',
  );
  expect(fixedPrices, findsNWidgets(2));
  await _reveal(tester, fixedPrices.first);
  await tester.enterText(fixedPrices.first, '95000');
  await tester.pumpAndSettle();
  await _reveal(tester, fixedPrices.last);
  await tester.enterText(fixedPrices.last, '45000');
  await tester.pumpAndSettle();
  await _tapContinue(tester);
  _expectNoUiException(tester, 'Invoice electricity and water step');
  await _tapContinue(tester);
  _expectNoUiException(tester, 'Invoice preview layout');
  final issue = find.byKey(const ValueKey('invoice_creation_issue_button'));
  expect(issue, findsOneWidget);
  await _reveal(tester, issue);
  await tester.tap(issue);
  await tester.pumpAndSettle(const Duration(seconds: 1));
  for (var attempt = 0; attempt < 150; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (issue.evaluate().isEmpty) break;
  }

  // Check the UI result before probing Firestore. Rules intentionally deny a
  // direct get of a document that was not created, so reading first would mask
  // the actual issue error as a misleading permission-denied.
  if (find.byType(InvoiceCreationPage).evaluate().isNotEmpty) {
    final pageCubit = tester
        .element(find.byType(InvoiceCreationPage))
        .read<InvoiceCreationCubit>();
    fail('Staging invoice issue failed: ${pageCubit.state.errorMessage}');
  }
  // Verify issuance while the document exists, then exercise the real detail
  // screen and API deletion flow.
  final before = await db.collection('Invoices').doc(invoiceId).get();
  expect(before.exists, isTrue);
  expect(before.data()?['invoice_status'], 'UNPAID');
  expect(before.data()?['paid_amount'], 0);
  final total = (before.data()?['total_amount'] as num).toInt();
  final originalDetails = await db
      .collection('InvoiceDetails')
      .where('invoice_id', isEqualTo: invoiceId)
      .get(const GetOptions(source: Source.server));
  expect(originalDetails.docs, isNotEmpty);

  unawaited(navigator.pushNamed(AppRoutes.billDetails, arguments: invoiceId));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  _expectNoUiException(tester, 'Issued invoice detail layout');
  expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
  await _recordPaymentThroughUi(tester, invoiceId, total);
  _expectNoUiException(tester, 'Cash payment dialog layout');
  final deleteButton = find.text('Xóa hóa đơn');
  await _reveal(tester, deleteButton);
  await tester.tap(deleteButton);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hóa đơn đã phát sinh thanh toán?'), findsOneWidget);
  expect(
    find.textContaining('không tự động hoàn tiền cho người thuê'),
    findsOneWidget,
  );
  final reason = _field('Lý do xóa *');
  await _reveal(tester, reason);
  await tester.enterText(reason, 'Hủy hóa đơn Staging đã thu đủ');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xóa hóa đơn').last);
  await tester.pumpAndSettle();
  final cancelled = await db
      .collection('Invoices')
      .doc(invoiceId)
      .get(const GetOptions(source: Source.server));
  if (cancelled.data()?['invoice_status'] != 'CANCELLED') {
    final visibleText = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .join(' | ');
    fail(
      'Paid invoice deletion did not complete. '
      'Staging UI response: $visibleText',
    );
  }
  expect(cancelled.data()?['invoice_status'], 'CANCELLED');
  expect(cancelled.data()?['paid_amount'], total);
  expect(cancelled.data()?['remaining_amount'], 0);
  final retainedPayments = await db
      .collection('PaymentTransactions')
      .where('invoice_id', isEqualTo: invoiceId)
      .get(const GetOptions(source: Source.server));
  expect(retainedPayments.docs, hasLength(2));
  final reissueId = '${invoiceId}_r1';
  final reissueInvoice = Map<String, dynamic>.from(before.data()!)
    ..['invoice_id'] = reissueId;
  final reissueDetails = [
    for (var index = 0; index < originalDetails.docs.length; index++)
      Map<String, dynamic>.from(originalDetails.docs[index].data())
        ..['invoice_detail_id'] = '${reissueId}_$index',
  ];
  final summaryBeforeReissue = await db
      .collection('ContractBillingSummaries')
      .doc(contract.id)
      .get(const GetOptions(source: Source.server));
  try {
    await BillingApiDataSource(
      auth: FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
      baseUrl: FirebaseEnvironment.apiBaseUrl,
    ).issueInvoice(
      invoiceId: reissueId,
      invoice: reissueInvoice,
      details: reissueDetails,
    );
    fail('Reissuing a paid cancellation must be blocked until reconciliation.');
  } on BillingApiException catch (error) {
    expect(error.code, 'CANCELLED_INVOICE_FUNDS_REQUIRE_RECONCILIATION');
  }
  final summary = await db
      .collection('ContractBillingSummaries')
      .doc(contract.id)
      .get(const GetOptions(source: Source.server));
  expect(
    summary.data()?['unpaid_invoice_count'],
    summaryBeforeReissue.data()?['unpaid_invoice_count'],
  );
  expect(
    find.text('Chi tiết hóa đơn'),
    findsNothing,
    reason: 'Successful deletion should close the invoice detail route.',
  );
}

Future<void> _runOwnerProfileServiceNotificationAcceptance(
  WidgetTester tester, {
  required String ownerUid,
}) async {
  const tenantId = String.fromEnvironment('STAGING_LIFECYCLE_TENANT_ID');
  const serviceId = String.fromEnvironment('STAGING_LIFECYCLE_SERVICE_ID');
  const notificationId = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_ID',
  );
  const notificationTitle = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_TITLE',
  );
  expect(tenantId, isNotEmpty);
  expect(serviceId, isNotEmpty);
  expect(notificationId, isNotEmpty);
  expect(notificationTitle, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);

  unawaited(navigator.pushNamed(AppRoutes.renterDetails, arguments: tenantId));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết người thuê'), findsOneWidget);
  final removeTenant = find.byTooltip('Xóa hoặc lưu trữ hồ sơ');
  expect(removeTenant, findsOneWidget);
  await _reveal(tester, removeTenant);
  await tester.tap(removeTenant);
  await tester.pumpAndSettle();
  expect(find.text('Xóa hoặc lưu trữ hồ sơ?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục'));
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final remainingTenant = await db
      .collection('Tenants')
      .where('owner_id', isEqualTo: ownerUid)
      .where('tenant_id', isEqualTo: tenantId)
      .get();
  final renterRemovalError = tester
      .widgetList<Text>(
        find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
      )
      .map((text) => text.data)
      .whereType<String>()
      .join(' ');
  expect(
    find.text('Chi tiết người thuê'),
    findsNothing,
    reason:
        'Renter deletion must complete through the UI and HTTPS API; '
        'recordStillExists=${remainingTenant.docs.isNotEmpty}, '
        'snackbar=$renterRemovalError',
  );
  expect(remainingTenant.docs, isEmpty);

  unawaited(
    navigator.pushNamed(AppRoutes.serviceDetails, arguments: serviceId),
  );
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Chi tiết dịch vụ'), findsOneWidget);
  await tester.tap(find.byTooltip('Thao tác khác'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xóa hoặc lưu trữ dịch vụ'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa dịch vụ?'), findsOneWidget);
  await tester.tap(find.text('Tiếp tục'));
  await tester.pumpAndSettle(const Duration(seconds: 3));
  final remainingService = await db
      .collection('Services')
      .where('owner_id', isEqualTo: ownerUid)
      .get();
  final archivedServices = remainingService.docs
      .where((doc) => doc.id == serviceId)
      .toList(growable: false);
  expect(archivedServices, hasLength(1));
  expect(archivedServices.single.data()['service_status'], 'PAUSED');
  final endedApplications = await db
      .collection('AppliedServices')
      .where('service_id', isEqualTo: serviceId)
      .get();
  expect(endedApplications.docs, isNotEmpty);
  expect(
    endedApplications.docs.every((doc) => doc.data()['effective_to'] != null),
    isTrue,
    reason: 'Archived service applications must keep history and end validity.',
  );

  // Keep the acceptance sequence grounded in the visible route stack even if
  // the service screen remains mounted while its catalogue stream refreshes.
  if (find.text('Chi tiết dịch vụ').evaluate().isNotEmpty) {
    final back = find.byTooltip('Quay lại');
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back.first);
      await tester.pumpAndSettle();
    }
  }
  unawaited(navigator.pushNamed(AppRoutes.notifications));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  expect(find.text('Thông báo'), findsOneWidget);
  final ownerMapping = await db
      .collection('AuthUidMappings')
      .doc(ownerUid)
      .get();
  final ownerUserId = ownerMapping.data()?['user_document_id'];
  expect(ownerUserId, isA<String>());
  final recipientQuery = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: ownerUserId)
      .get(const GetOptions(source: Source.server));
  expect(
    recipientQuery.docs.any((doc) => doc.id == notificationId),
    isTrue,
    reason:
        'The Owner SDK must see the exact personal notification by recipient query.',
  );
  final notificationTitleFinder = find.text(notificationTitle);
  for (var attempt = 0; attempt < 20; attempt++) {
    if (notificationTitleFinder.evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  final fixtureNotice = await db
      .collection('Notifications')
      .doc(notificationId)
      .get();
  expect(fixtureNotice.data()?['title'], notificationTitle);
  final visibleNotificationText = tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
      .where((text) => text.isNotEmpty)
      .toList(growable: false);
  expect(
    notificationTitleFinder,
    findsOneWidget,
    reason:
        'Notification stream did not render the recipient-scoped fixture: '
        '$visibleNotificationText',
  );
  await tester.longPress(notificationTitleFinder);
  await tester.pumpAndSettle();
  expect(find.text('1 đã chọn'), findsOneWidget);
  await tester.tap(find.byTooltip('Xóa đã chọn'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa thông báo đã chọn?'), findsOneWidget);
  expect(find.textContaining('Sẽ xóa 1 thông báo'), findsOneWidget);
  await tester.tap(find.text('Xóa').last);
  await tester.pumpAndSettle(const Duration(seconds: 2));
  final remainingNotifications = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: ownerUserId)
      .get(const GetOptions(source: Source.server));
  expect(
    remainingNotifications.docs.any((doc) => doc.id == notificationId),
    isFalse,
  );
}

Future<void> _runOwnerNotificationOnlyAcceptance(
  WidgetTester tester,
  String ownerUid,
) async {
  const notificationId = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_ID',
  );
  const notificationTitle = String.fromEnvironment(
    'STAGING_LIFECYCLE_NOTIFICATION_TITLE',
  );
  expect(notificationId, isNotEmpty);
  expect(notificationTitle, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final mapping = await db.collection('AuthUidMappings').doc(ownerUid).get();
  final userId = mapping.data()?['user_document_id'];
  expect(userId, isA<String>());
  final scoped = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: userId)
      .get(const GetOptions(source: Source.server));
  expect(scoped.docs.any((doc) => doc.id == notificationId), isTrue);

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.notifications));
  await tester.pumpAndSettle(const Duration(seconds: 1));
  final title = find.text(notificationTitle);
  for (var attempt = 0; attempt < 20; attempt++) {
    if (title.evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
  }
  final visibleTexts = tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
      .where((text) => text.isNotEmpty)
      .toList(growable: false);
  expect(title, findsOneWidget, reason: 'Owner notification UI: $visibleTexts');
  await tester.longPress(title);
  await tester.pumpAndSettle();
  expect(find.text('1 đã chọn'), findsOneWidget);
  await tester.tap(find.byTooltip('Đánh dấu đã đọc'));
  await tester.pumpAndSettle();
  final readNotice = await db
      .collection('Notifications')
      .doc(notificationId)
      .get(const GetOptions(source: Source.server));
  expect(readNotice.data()?['is_read'], isTrue);

  await tester.longPress(title);
  await tester.pumpAndSettle();
  expect(find.text('1 đã chọn'), findsOneWidget);
  await tester.tap(find.byTooltip('Xóa đã chọn'));
  await tester.pumpAndSettle();
  expect(find.text('Xóa thông báo đã chọn?'), findsOneWidget);
  expect(find.textContaining('Sẽ xóa 1 thông báo'), findsOneWidget);
  await tester.tap(find.text('Xóa').last);
  await tester.pumpAndSettle();
  var after = await db
      .collection('Notifications')
      .where('recipient_user_id', isEqualTo: userId)
      .get(const GetOptions(source: Source.server));
  for (
    var attempt = 0;
    attempt < 20 && after.docs.any((doc) => doc.id == notificationId);
    attempt++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    after = await db
        .collection('Notifications')
        .where('recipient_user_id', isEqualTo: userId)
        .get(const GetOptions(source: Source.server));
  }
  expect(
    after.docs.any((doc) => doc.id == notificationId),
    isFalse,
    reason:
        'Server query still contains personal notification: '
        '${after.docs.map((doc) => doc.id).toList()}',
  );
}

Future<void> _runCutoverRollForwardAcceptance(WidgetTester tester) async {
  const invoiceId = String.fromEnvironment(
    'STAGING_CUTOVER_INVOICE_ID',
    defaultValue: 'rfstg_room_cutover_post_202703',
  );
  const contractId = 'rfstg_contract_cutover_post';
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  final invoiceRef = db.collection('Invoices').doc(invoiceId);
  final before = await invoiceRef.get();
  expect(before.exists, isTrue);
  expect(before.data()?['contract_id'], contractId);
  final beforeStatus = before.data()?['invoice_status'];
  expect(beforeStatus, anyOf('UNPAID', 'PARTIALLY_PAID', 'PAID'));
  final paymentsBefore = await db
      .collection('PaymentTransactions')
      .where('invoice_id', isEqualTo: invoiceId)
      .get();
  final paymentCountBefore = paymentsBefore.docs.length;
  expect(
    paymentCountBefore,
    beforeStatus == 'PAID' ? 1 : greaterThanOrEqualTo(0),
  );

  final summaryRef = db.collection('ContractBillingSummaries').doc(contractId);
  final summaryBefore = await summaryRef.get();
  expect(summaryBefore.exists, isTrue);
  expect(
    summaryBefore.data()?['unpaid_invoice_count'],
    beforeStatus == 'PAID' ? 0 : 1,
  );

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.billDetails, arguments: invoiceId));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
  if (beforeStatus != 'PAID') {
    final paymentButton = find.text('Xác nhận thanh toán');
    await _reveal(tester, paymentButton);
    await tester.tap(paymentButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanh toán toàn bộ'));
    await tester.tap(find.text('Xác nhận đã nhận tiền'));
    await _waitForPaymentDialogToClose(tester);
  }

  final paid = await invoiceRef.get();
  expect(paid.data()?['invoice_status'], 'PAID');
  expect(paid.data()?['remaining_amount'], 0);
  final paymentsAfter = await db
      .collection('PaymentTransactions')
      .where('invoice_id', isEqualTo: invoiceId)
      .get();
  expect(
    paymentsAfter.docs,
    hasLength(
      beforeStatus == 'PAID' ? paymentCountBefore : paymentCountBefore + 1,
    ),
  );
  final summaryAfter = await summaryRef.get();
  expect(summaryAfter.data()?['unpaid_invoice_count'], 0);
  expect(summaryAfter.data()?['last_operation_type'], 'PAYMENT_RECORDED');
}

Future<void> _runOwnerLifecycleAcceptance(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
  const invoiceId = 'rfstg_room_paid_202701';
  const roomId = 'rfstg_room_paid';

  unawaited(navigator.pushNamed(AppRoutes.billDetails, arguments: invoiceId));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
  final invoiceFailure = find.textContaining('Không thể tải hóa đơn');
  expect(
    invoiceFailure,
    findsNothing,
    reason: invoiceFailure.evaluate().isEmpty
        ? null
        : invoiceFailure.evaluate().map((element) => element.widget).join('\n'),
  );
  expect(find.text('Không tìm thấy hóa đơn.'), findsNothing);

  var invoice = await db.collection('Invoices').doc(invoiceId).get();
  var remaining = (invoice.data()?['remaining_amount'] as num?)?.toInt() ?? 0;
  if (remaining > 0) {
    expect(find.text('Xác nhận thanh toán'), findsOneWidget);
    final partialAmount = remaining ~/ 2;
    final paymentButton = find.text('Xác nhận thanh toán');
    await _reveal(tester, paymentButton);
    await tester.tap(paymentButton);
    await tester.pumpAndSettle();
    final amount = _field('Số tiền đã nhận (đ)');
    await _reveal(tester, amount);
    await tester.enterText(amount, '$partialAmount');
    await tester.tap(find.text('Xác nhận đã nhận tiền'));
    await _waitForPaymentDialogToClose(tester);

    invoice = await db.collection('Invoices').doc(invoiceId).get();
    remaining = (invoice.data()?['remaining_amount'] as num?)?.toInt() ?? 0;
    expect(remaining, greaterThan(0));
    expect(invoice.data()?['invoice_status'], 'PARTIALLY_PAID');
    await _reveal(tester, paymentButton);
    await tester.tap(paymentButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanh toán toàn bộ'));
    await tester.tap(find.text('Xác nhận đã nhận tiền'));
    await _waitForPaymentDialogToClose(tester);
  }

  invoice = await db.collection('Invoices').doc(invoiceId).get();
  expect(invoice.data()?['invoice_status'], 'PAID');
  expect(invoice.data()?['remaining_amount'], 0);

  final ownerUid = FirebaseAuth.instanceFor(
    app: FirebaseEnvironment.app,
  ).currentUser!.uid;
  final currentActiveContracts = await db
      .collection('Contracts')
      .where('owner_id', isEqualTo: ownerUid)
      .where('room_id', isEqualTo: roomId)
      .where('contract_status', isEqualTo: 'ACTIVE')
      .get();
  expect(currentActiveContracts.docs, hasLength(1));
  final contractId = currentActiveContracts.docs.single.id;
  final contractRef = db.collection('Contracts').doc(contractId);
  final contract = await contractRef.get();
  if (contract.data()?['contract_status'] == 'ACTIVE') {
    unawaited(
      navigator.pushNamed(AppRoutes.contractTermination, arguments: contractId),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Thanh lý hợp đồng'), findsOneWidget);
    final noInvoice = find.byKey(
      const Key('contractNoFinalInvoiceConfirmation'),
    );
    await _reveal(tester, noInvoice);
    await tester.tap(noInvoice);
    await _enter(tester, 'Lý do thanh lý', 'Kiểm thử Staging kết thúc thuê');
    final deposit = (contract.data()?['deposit_amount'] as num?)?.toInt() ?? 0;
    await _enter(tester, 'Tiền cọc thực tế đã nhận (đ)', '$deposit');
    await _enter(tester, 'Khoản khấu trừ (đ)', '0');
    final refundConfirm = find.text(
      'Tôi xác nhận đã hoàn trả số tiền trên cho người thuê',
    );
    await _reveal(tester, refundConfirm);
    await tester.tap(refundConfirm);
    final submit = find.byKey(const Key('contractTerminationSubmitButton'));
    await _reveal(tester, submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  }

  expect((await contractRef.get()).data()?['contract_status'], 'ENDED');
  final roomRef = db.collection('Rooms').doc(roomId);
  expect((await roomRef.get()).data()?['room_status'], 'AVAILABLE');

  final active = await db
      .collection('Contracts')
      .where(
        'owner_id',
        isEqualTo: FirebaseAuth.instanceFor(
          app: FirebaseEnvironment.app,
        ).currentUser!.uid,
      )
      .where('room_id', isEqualTo: roomId)
      .where('contract_status', isEqualTo: 'ACTIVE')
      .get();
  String replacementId;
  if (active.docs.isNotEmpty) {
    replacementId = active.docs.single.id;
  } else {
    unawaited(navigator.pushNamed(AppRoutes.roomDetails, arguments: roomId));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final create = find.text('Tạo hợp đồng').last;
    await _reveal(tester, create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    await _enter(tester, 'Họ và tên', 'Staging Replacement Tenant Two');
    await _enter(tester, 'Số điện thoại', '0909876544');
    await _enter(tester, 'Tiền cọc (đ)', '0');
    await tester.tap(find.text('Tạo hợp đồng').last);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    final created = await db
        .collection('Contracts')
        .where(
          'owner_id',
          isEqualTo: FirebaseAuth.instanceFor(
            app: FirebaseEnvironment.app,
          ).currentUser!.uid,
        )
        .where('room_id', isEqualTo: roomId)
        .where('contract_status', isEqualTo: 'ACTIVE')
        .get();
    expect(created.docs, hasLength(1));
    replacementId = created.docs.single.id;
  }
  final replacement = await db.collection('Contracts').doc(replacementId).get();
  final replacementTenantId = replacement.data()?['tenant_id'];
  expect(replacementTenantId, isA<String>());
}

Future<void> _runTenantLifecycleAcceptance(
  WidgetTester tester,
  String tenantUid,
) async {
  const replacementId = String.fromEnvironment(
    'STAGING_REPLACEMENT_CONTRACT_ID',
  );
  expect(replacementId, isNotEmpty);
  const replacementTenantId = String.fromEnvironment(
    'STAGING_REPLACEMENT_TENANT_ID',
  );
  expect(replacementTenantId, isNotEmpty);
  const replacementInvoiceId = String.fromEnvironment(
    'STAGING_REPLACEMENT_INVOICE_ID',
  );
  expect(replacementInvoiceId, isNotEmpty);
  final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);

  final oldContract = await db
      .collection('Contracts')
      .doc('rfstg_contract_paid')
      .get();
  expect(oldContract.data()?['contract_status'], 'ENDED');
  final paidInvoice = await db
      .collection('Invoices')
      .doc('rfstg_room_paid_202701')
      .get();
  expect(paidInvoice.data()?['invoice_status'], 'PAID');
  expect(
    paidInvoice.data()?['paid_amount'],
    paidInvoice.data()?['total_amount'],
  );

  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.pushNamed(AppRoutes.tenantContract));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  final hasOldContract = find
      .textContaining('rfstg_contract_paid')
      .evaluate()
      .isNotEmpty;
  if (!hasOldContract) {
    final empty = find.text('Bạn chưa có hợp đồng.').evaluate().isNotEmpty;
    final unlinked = find
        .text('Tài khoản chưa có hồ sơ thuê được liên kết.')
        .evaluate()
        .isNotEmpty;
    final failed = find
        .text('Không thể tải hợp đồng. Vui lòng thử lại.')
        .evaluate()
        .isNotEmpty;
    fail(
      'Tenant contract UI has no old contract (empty=$empty, unlinked=$unlinked, failed=$failed).',
    );
  }
  expect(find.textContaining('rfstg_contract_paid'), findsOneWidget);
  expect(find.text('Không thể tải hợp đồng. Vui lòng thử lại.'), findsNothing);

  var deniedReplacementRead = false;
  try {
    await db.collection('Contracts').doc(replacementId).get();
  } on FirebaseException catch (error) {
    deniedReplacementRead = error.code == 'permission-denied';
  }
  expect(deniedReplacementRead, isTrue);

  var deniedReplacementTenantRead = false;
  try {
    await db.collection('Tenants').doc(replacementTenantId).get();
  } on FirebaseException catch (error) {
    deniedReplacementTenantRead = error.code == 'permission-denied';
  }
  expect(deniedReplacementTenantRead, isTrue);

  var deniedReplacementContractQuery = false;
  try {
    await db
        .collection('Contracts')
        .where('tenant_id', isEqualTo: replacementTenantId)
        .get();
  } on FirebaseException catch (error) {
    deniedReplacementContractQuery = error.code == 'permission-denied';
  }
  expect(deniedReplacementContractQuery, isTrue);

  var deniedReplacementInvoiceRead = false;
  try {
    await db.collection('Invoices').doc(replacementInvoiceId).get();
  } on FirebaseException catch (error) {
    deniedReplacementInvoiceRead = error.code == 'permission-denied';
  }
  expect(deniedReplacementInvoiceRead, isTrue);

  var deniedReplacementInvoiceQuery = false;
  try {
    await db
        .collection('Invoices')
        .where('tenant_id', isEqualTo: replacementTenantId)
        .get();
  } on FirebaseException catch (error) {
    deniedReplacementInvoiceQuery = error.code == 'permission-denied';
  }
  expect(deniedReplacementInvoiceQuery, isTrue);

  for (final detailId in <String>[
    '${replacementInvoiceId}_0',
    '${replacementInvoiceId}_ELECTRICITY',
    '${replacementInvoiceId}_WATER',
  ]) {
    var deniedDetailRead = false;
    try {
      await db.collection('InvoiceDetails').doc(detailId).get();
    } on FirebaseException catch (error) {
      deniedDetailRead = error.code == 'permission-denied';
    }
    expect(
      deniedDetailRead,
      isTrue,
      reason: 'Tenant read must be denied for $detailId.',
    );
  }

  final currentPageContext = tester.element(find.text('Hợp đồng').first);
  final activeNavigator = Navigator.of(currentPageContext);
  unawaited(
    activeNavigator.push(
      MaterialPageRoute<void>(builder: (_) => const TenantNotificationsPage()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  expect(
    find.text('Không thể tải thông báo.'),
    findsNothing,
    reason: 'Firestore notification stream must load for the signed-in Tenant.',
  );
  if (find.text('Hợp đồng đã thanh lý').evaluate().isEmpty) {
    final notificationText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    fail(
      'Tenant notification page did not render termination notification: $notificationText',
    );
  }
  expect(find.text('Hợp đồng đã thanh lý'), findsAtLeastNWidgets(1));
  expect(find.text('Đã xác nhận thanh toán'), findsAtLeastNWidgets(1));

  final notificationPageContext = tester.element(find.text('Thông báo').first);
  final mapping = await db.collection('AuthUidMappings').doc(tenantUid).get();
  final userDocumentId = mapping.data()?['user_document_id'] as String?;
  expect(userDocumentId, isNotEmpty);
  final linkedProfiles = await db
      .collection('Tenants')
      .where('user_id', isEqualTo: userDocumentId)
      .where('link_status', isEqualTo: 'LINKED')
      .get();
  final invoiceQueryResults = <String>[];
  for (final profile in linkedProfiles.docs) {
    try {
      final query = await db
          .collection('Invoices')
          .where('tenant_id', isEqualTo: profile.id)
          .where('owner_id', isEqualTo: profile.data()['owner_id'])
          .where('tenant_user_id', isEqualTo: userDocumentId)
          .where(
            'invoice_status',
            whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID'],
          )
          .get();
      invoiceQueryResults.add('${profile.id}:${query.size}');
    } on FirebaseException catch (error) {
      invoiceQueryResults.add('${profile.id}:${error.code}');
    }
  }
  final repositoryInvoices = await FirestoreTenantBillRepository(
    db,
    FirebaseAuth.instanceFor(app: FirebaseEnvironment.app),
  ).getInvoices(userDocumentId!);
  expect(repositoryInvoices, isNotEmpty);
  expect(
    repositoryInvoices.any((invoice) => invoice.period.month == 1),
    isTrue,
  );
  unawaited(
    Navigator.of(notificationPageContext).pushNamed(AppRoutes.tenantBills),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
  await tester.pumpAndSettle();
  if (find.textContaining('Đã thanh toán (').evaluate().isEmpty) {
    final visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    fail(
      'Tenant invoice page did not show the paid filter; '
      'title=${find.text('Quản lý hóa đơn').evaluate().isNotEmpty}, '
      'loading=${find.byType(CircularProgressIndicator).evaluate().isNotEmpty}, '
      'failure=${find.text('Không thể tải danh sách hóa đơn.').evaluate().isNotEmpty}, '
      'empty=${find.text('Chưa có hóa đơn nào.').evaluate().isNotEmpty}, '
      'profileCount=${linkedProfiles.size}, invoiceQueries=$invoiceQueryResults, '
      'text=$visibleText',
    );
  }
  expect(find.textContaining('Đã thanh toán ('), findsOneWidget);
  expect(find.text('Hóa đơn tháng 01/2027'), findsAtLeastNWidgets(1));
  expect(tenantUid, isNotEmpty);
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _field(label);
  await _reveal(tester, field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 12; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      return;
    }
    final scrollable = find.byType(Scrollable).last;
    await tester.drag(scrollable, const Offset(0, -280));
    await tester.pumpAndSettle();
  }
  expect(finder, findsOneWidget);
}

Future<void> _waitForPaymentDialogToClose(WidgetTester tester) async {
  final dialogTitle = find.text('Xác nhận thanh toán tiền mặt');
  for (var attempt = 0; attempt < 150; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (dialogTitle.evaluate().isEmpty) return;
  }
  fail('Payment dialog did not close after the Backend completed the write.');
}

Future<Object?> _probeManagerRead(
  String label,
  Future<Object?> Function() read,
) async {
  try {
    return await read();
  } on FirebaseException catch (error) {
    fail('Manager catalog Rules denial at $label: ${error.code}');
  }
}
