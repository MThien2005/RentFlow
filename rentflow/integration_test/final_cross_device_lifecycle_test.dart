import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/bill/data/datasources/billing_api_data_source.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/contract/data/datasources/contract_termination_api_data_source.dart';
import 'package:rentflow/features/contract/data/repositories/firestore_owner_contract_repository.dart';
import 'package:rentflow/features/contract/data/repositories/hybrid_contract_termination_repository.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/contract_termination_api_repository.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/presentation/bloc/contract_termination_cubit.dart';
import 'package:rentflow/features/contract/presentation/pages/contract_termination_page.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/notifications/domain/entities/in_app_notification.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/bill/domain/repositories/tenant_bill_repository.dart';
import 'package:rentflow/features/tenant/contract/data/repositories/firestore_tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/contract/domain/entities/tenant_active_contract.dart';
import 'package:rentflow/features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/contract/presentation/widgets/tenant_contract_card.dart';
import 'package:rentflow/features/tenant/link/data/firestore_tenant_link_repository.dart';

const _authPort = int.fromEnvironment('FIREBASE_AUTH_EMULATOR_PORT');
const _firestorePort = int.fromEnvironment('FIRESTORE_EMULATOR_PORT');
const _stage = String.fromEnvironment('FINAL_LIFECYCLE_STAGE');
const _ownerPassword = 'Owner-invoice-test-password-42!';
const _tenantPassword = 'Cash-payment-tenant-password-42!';
const _replacementTenantPassword = 'Replacement-tenant-password-42!';
const _fixturePath = 'TestFixtures/shared-owner-invoice';
const _lifecyclePath = 'TestFixtures/shared-cross-device-lifecycle';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Final Owner/Tenant lifecycle stage: $_stage', (tester) async {
    if (!FirebaseEnvironment.useEmulators ||
        !FirebaseEnvironment.useHybridBillingApi ||
        !FirebaseEnvironment.useContractBillingSummaries) {
      fail('Expected Hybrid Auth/Firestore Emulator, API and summary flags.');
    }
    if (!const {
      'TENANT_BEFORE',
      'OWNER_TERMINATE',
      'TENANT_AFTER',
    }.contains(_stage)) {
      fail('FINAL_LIFECYCLE_STAGE must name a supported stage.');
    }
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
    final fixture = await _readFields(_fixturePath);
    final tenantEmail = _string(fixture, 'tenant_email');
    final ownerEmail = _string(fixture, 'owner_email');
    final oldContractId = _string(fixture, 'contract_id');
    final propertyId = _string(fixture, 'property_id');
    final roomId = _string(fixture, 'room_id');
    final tenantProfileId = _string(fixture, 'tenant_profile_id');
    final tenantUserId = _string(fixture, 'tenant_user_document_id');
    final invoiceId = _string(fixture, 'invoice_id');
    final finalInvoiceId = _string(fixture, 'final_invoice_id');

    if (_stage == 'TENANT_BEFORE') {
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: tenantEmail,
        password: _tenantPassword,
      );
      final contracts = FirestoreTenantContractRepository(db);
      final overview = await contracts.getContracts(tenantUserId);
      final old = overview.contracts.singleWhere(
        (item) => item.id == oldContractId,
      );
      expect(old.contractStatus, TenantContractStatus.active);
      final invoices = await FirestoreTenantBillRepository(
        db,
        auth,
      ).getInvoices(tenantUserId);
      final currentInvoice = invoices.singleWhere(
        (item) => item.id == invoiceId,
      );
      expect(currentInvoice.paidAmount, currentInvoice.total);
      expect(currentInvoice.remaining, 0);
      expect(currentInvoice.payments, hasLength(2));
      final paymentNotices = await FirestoreNotificationRepository(
        db,
        auth,
      ).watchNotifications().first.timeout(const Duration(seconds: 15));
      expect(
        paymentNotices.any(
          (item) =>
              item.type == InAppNotificationType.invoicePaymentReceived &&
              item.invoiceId == invoiceId,
        ),
        isTrue,
      );
      final authCubit = await _authCubit(auth, db);
      addTearDown(authCubit.close);
      final router = await _mountTenant(
        tester,
        db,
        auth: auth,
        authCubit: authCubit,
      );
      router.pushNamed(AppRoutes.tenantContract);
      await _pumpFor(tester, const Duration(seconds: 2));
      final oldCard = find.byWidgetPredicate(
        (widget) =>
            widget is TenantContractDetailCard &&
            widget.contract.id == oldContractId,
      );
      expect(oldCard, findsOneWidget);
      expect(
        tester
            .widget<TenantContractDetailCard>(oldCard)
            .contract
            .contractStatus,
        TenantContractStatus.active,
      );
      expect(tester.takeException(), isNull);
      return;
    }

    if (_stage == 'OWNER_TERMINATE') {
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: ownerEmail,
        password: _ownerPassword,
      );
      final roomData = FirestoreRoomDataSource(db, auth);
      final ownerContracts = FirestoreOwnerContractRepository(
        db,
        auth,
        roomData,
      );
      final ownerBills = FirestoreOwnerInvoiceRepository(
        db,
        auth,
        roomData,
        billingApi: BillingApiDataSource(
          auth: auth,
          baseUrl: FirebaseEnvironment.apiBaseUrl,
        ),
      );
      final termination = HybridContractTerminationRepository(
        ContractTerminationApiDataSource(
          auth: auth,
          baseUrl: FirebaseEnvironment.apiBaseUrl,
        ),
      );
      final beforeTermination = await ownerContracts.getContract(oldContractId);
      if (beforeTermination?.contractEnded != true) {
        final authCubit = await _authCubit(auth, db);
        addTearDown(authCubit.close);
        final router = await _mountOwner(
          tester,
          authCubit,
          ownerContracts,
          ownerBills,
          termination,
        );
        router.pushNamed(
          AppRoutes.contractTermination,
          arguments: oldContractId,
        );
        await _pumpFor(tester, const Duration(seconds: 2));
        expect(find.text('Thanh lý hợp đồng'), findsOneWidget);
        final terminationState = BlocProvider.of<ContractTerminationCubit>(
          tester.element(find.byType(ContractTerminationPage)),
        ).state;
        expect(terminationState, isA<ContractTerminationReady>());
        final ready = terminationState as ContractTerminationReady;
        expect(ready.outstandingInvoices, isEmpty);
        expect(
          ready.invoices.any((invoice) => invoice.id == finalInvoiceId),
          isTrue,
          reason:
              'The issued and paid final invoice must remain linked to the contract.',
        );

        Finder textField(String label) => find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == label,
        );
        Future<void> reveal(Finder target) async {
          for (var attempt = 0; attempt < 10; attempt++) {
            if (target.evaluate().isNotEmpty) {
              await tester.ensureVisible(target);
              await tester.pumpAndSettle();
              return;
            }
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -300),
            );
            await tester.pumpAndSettle();
          }
          expect(target, findsOneWidget);
        }

        final received = textField('Tiền cọc thực tế đã nhận (đ)');
        await reveal(received);
        await tester.enterText(received, '500000');
        final reason = textField('Lý do thanh lý');
        await reveal(reason);
        await tester.enterText(reason, 'Hai bên thống nhất kết thúc thuê');
        final deduction = textField('Khoản khấu trừ (đ)');
        await reveal(deduction);
        await tester.enterText(deduction, '0');
        tester.binding.focusManager.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final refund = find.ancestor(
          of: find.text('Tôi xác nhận đã hoàn trả số tiền trên cho người thuê'),
          matching: find.byType(CheckboxListTile),
        );
        await reveal(refund);
        await tester.tap(refund);
        await tester.pumpAndSettle();
        final submit = find.byKey(const Key('contractTerminationSubmitButton'));
        await reveal(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xác nhận').last);
        await _pumpFor(tester, const Duration(seconds: 2));
      }

      final ended = await ownerContracts.getContract(oldContractId);
      expect(ended?.contractEnded, isTrue);
      final oldTenantNotice = await _readFields(
        'Notifications/${oldContractId}_CONTRACT_TERMINATED',
      );
      expect(_string(oldTenantNotice, 'recipient_user_id'), tenantUserId);

      final activeRoomContracts = await db
          .collection('Contracts')
          .where('owner_id', isEqualTo: auth.currentUser!.uid)
          .where('room_id', isEqualTo: roomId)
          .where('contract_status', isEqualTo: 'ACTIVE')
          .get(const GetOptions(source: Source.server));
      expect(
        (await db.collection('Rooms').doc(roomId).get()).data()?['room_status'],
        activeRoomContracts.docs.isEmpty ? 'AVAILABLE' : 'OCCUPIED',
      );
      final replacementId = activeRoomContracts.docs.isEmpty
          ? await ownerContracts.createContract(
              ContractDraft(
                propertyId: propertyId,
                roomId: roomId,
                tenantName: 'Tenant Replacement Privacy Check',
                tenantPhone: '0912345678',
                endDate: DateTime.now().add(const Duration(days: 365)),
                monthlyRent: 1234567,
                depositAmount: 0,
                note: 'Cross-device re-let integration fixture',
              ),
            )
          : activeRoomContracts.docs.single.id;
      final replacement = await ownerContracts.getContract(replacementId);
      expect(replacement?.contractEnded, isFalse);
      expect(replacement?.roomId, roomId);
      final replacementContract = await db
          .collection('Contracts')
          .doc(replacementId)
          .get(const GetOptions(source: Source.server));
      final replacementTenantId =
          replacementContract.data()?['tenant_id'] as String;
      final replacementTenant = await db
          .collection('Tenants')
          .doc(replacementTenantId)
          .get(const GetOptions(source: Source.server));
      if (replacementTenant.data()?['user_id'] == null) {
        final linkRepository = FirestoreTenantLinkRepository(db, auth);
        final invitationCode = await linkRepository.createInvitation(
          replacementTenantId,
        );
        final invitationId = sha256
            .convert(utf8.encode(invitationCode))
            .toString();
        final newTenantEmail = 'replacement-$replacementId@example.invalid'
            .toLowerCase();
        final tenantApp = await Firebase.initializeApp(
          name: 'replacement-tenant-$replacementId',
          options: FirebaseEnvironment.app.options,
        );
        final tenantAuth = FirebaseAuth.instanceFor(app: tenantApp)
          ..useAuthEmulator('127.0.0.1', _authPort);
        final tenantDb = FirebaseFirestore.instanceFor(app: tenantApp)
          ..useFirestoreEmulator('127.0.0.1', _firestorePort);
        try {
          await tenantAuth.createUserWithEmailAndPassword(
            email: newTenantEmail,
            password: _replacementTenantPassword,
          );
        } on FirebaseAuthException catch (error) {
          if (error.code != 'email-already-in-use') rethrow;
          await tenantAuth.signInWithEmailAndPassword(
            email: newTenantEmail,
            password: _replacementTenantPassword,
          );
        }
        if (!tenantAuth.currentUser!.emailVerified) {
          await tenantAuth.currentUser!.sendEmailVerification();
          final codesClient = HttpClient();
          try {
            final matchingCodes = <Map<String, dynamic>>[];
            for (var attempt = 0; attempt < 20; attempt++) {
              final codeRequest = await codesClient.getUrl(
                Uri.parse(
                  'http://127.0.0.1:$_authPort/emulator/v1/projects/demo-rentflow/oobCodes',
                ),
              );
              final codeResponse = await codeRequest.close();
              final codePayload =
                  jsonDecode(await utf8.decodeStream(codeResponse))
                      as Map<String, dynamic>;
              final oobCodes = (codePayload['oobCodes'] as List<dynamic>)
                  .cast<Map<String, dynamic>>();
              matchingCodes.addAll(
                oobCodes.where(
                  (item) =>
                      (item['email'] as String?)?.toLowerCase() ==
                      newTenantEmail,
                ),
              );
              if (matchingCodes.isNotEmpty) break;
              await Future<void>.delayed(const Duration(milliseconds: 250));
            }
            expect(matchingCodes, isNotEmpty);
            await tenantAuth.applyActionCode(
              matchingCodes.last['oobCode'] as String,
            );
          } finally {
            codesClient.close(force: true);
          }
        }
        await tenantAuth.currentUser!.reload();
        await tenantAuth.currentUser!.getIdToken(true);
        final newTenantUid = tenantAuth.currentUser!.uid;
        await FirestoreAuthDataSource(tenantDb).createRegistration(
          role: UserRole.tenant,
          uid: newTenantUid,
          email: newTenantEmail,
          fullName: 'Tenant Replacement Privacy Check',
          phoneNumber: '0912345678',
        );
        await FirestoreTenantLinkRepository(
          tenantDb,
          tenantAuth,
        ).submitInvitation(invitationCode);
        await linkRepository.approveRequest(invitationId, newTenantUid);
        await tenantAuth.signOut();
        await tenantApp.delete();
      }
      final nextMonth = DateTime(DateTime.now().year, DateTime.now().month + 1);
      final replacementInvoiceId =
          '${roomId}_${nextMonth.year}${nextMonth.month.toString().padLeft(2, '0')}';
      final replacementCatalog = await ownerBills.getCatalog(
        propertyId: propertyId,
        periodStart: nextMonth,
      );
      expect(
        replacementCatalog.rooms.where((room) => room.room.id == roomId),
        hasLength(1),
        reason: replacementCatalog.warnings.join(' | '),
      );
      final existingReplacementInvoices = (await ownerBills.getDirectory())
          .invoices
          .where((invoice) => invoice.id == replacementInvoiceId);
      if (existingReplacementInvoices.isEmpty) {
        final replacementInvoice = await ownerBills.createInvoice(
          InvoiceCreationRequest(
            propertyId: propertyId,
            roomId: roomId,
            billingPeriod:
                '${nextMonth.month.toString().padLeft(2, '0')}/${nextMonth.year}',
            dueDate: DateTime(nextMonth.year, nextMonth.month + 1, 5),
            serviceQuantities: const {},
            electricityMode: InvoiceElectricityBillingMode.fixedPerRoom,
            waterMode: InvoiceWaterBillingMode.fixedPerRoom,
            electricityUnitPrice: 1,
            waterUnitPrice: 1,
            rentCalculationMethod: RentCalculationMethod.actualDays,
          ),
        );
        expect(replacementInvoice.contractId, replacementId);
      } else {
        expect(existingReplacementInvoices.single.contractId, replacementId);
      }
      final ownerInvoiceAuthCubit = await _authCubit(auth, db);
      addTearDown(ownerInvoiceAuthCubit.close);
      final ownerInvoiceRouter = await _mountOwner(
        tester,
        ownerInvoiceAuthCubit,
        ownerContracts,
        ownerBills,
        termination,
      );
      ownerInvoiceRouter.pushNamed(AppRoutes.bills);
      await _pumpFor(tester, const Duration(seconds: 2));
      expect(find.text('Danh sách hóa đơn'), findsOneWidget);
      expect(find.textContaining('01/2027'), findsWidgets);
      expect(tester.takeException(), isNull);
      final replacementTenantData = await db
          .collection('Contracts')
          .doc(replacementId)
          .get(const GetOptions(source: Source.server));
      expect(replacementTenantData.data()?['tenant_id'], replacementTenantId);
      final replacementTenantUserId =
          replacementTenant.data()?['user_id'] as String;
      final replacementTenantEmail =
          'replacement-$replacementId@example.invalid'.toLowerCase();
      await _writeFields(_lifecyclePath, {
        'old_contract_id': oldContractId,
        'old_invoice_id': invoiceId,
        'old_final_invoice_id': finalInvoiceId,
        'replacement_contract_id': replacementId,
        'replacement_invoice_id': replacementInvoiceId,
        'replacement_tenant_profile_id': replacementTenantId,
        'replacement_tenant_user_id': replacementTenantUserId,
        'replacement_tenant_email': replacementTenantEmail,
        'room_id': roomId,
        'old_tenant_user_id': tenantUserId,
        'old_tenant_profile_id': tenantProfileId,
      });
      expect(
        (await db.collection('ContractRoomLocks').doc(roomId).get())
            .data()?['contract_id'],
        replacementId,
      );
      expect(tester.takeException(), isNull);
      return;
    }

    final lifecycle = await _readFields(_lifecyclePath);
    final replacementId = _string(lifecycle, 'replacement_contract_id');
    final replacementInvoiceId = _string(lifecycle, 'replacement_invoice_id');
    final replacementTenantId = _string(
      lifecycle,
      'replacement_tenant_profile_id',
    );
    final replacementTenantUserId = _string(
      lifecycle,
      'replacement_tenant_user_id',
    );
    final replacementTenantEmail = _string(
      lifecycle,
      'replacement_tenant_email',
    );
    await auth.signOut();
    await auth.signInWithEmailAndPassword(
      email: tenantEmail,
      password: _tenantPassword,
    );
    final tenantContracts = FirestoreTenantContractRepository(db);
    final overview = await tenantContracts.getContracts(tenantUserId);
    final old = overview.contracts.singleWhere(
      (item) => item.id == oldContractId,
    );
    expect(old.contractStatus, TenantContractStatus.ended);
    expect(old.terminationReason, isNotEmpty);
    final invoices = await FirestoreTenantBillRepository(
      db,
      auth,
    ).getInvoices(tenantUserId);
    expect(
      invoices.map((item) => item.id),
      containsAll([invoiceId, finalInvoiceId]),
    );
    expect(invoices.singleWhere((item) => item.id == invoiceId).remaining, 0);
    expect(
      invoices.singleWhere((item) => item.id == finalInvoiceId).remaining,
      0,
    );
    final notices = await FirestoreNotificationRepository(
      db,
      auth,
    ).watchNotifications().first.timeout(const Duration(seconds: 15));
    expect(
      notices.any(
        (item) =>
            item.type == InAppNotificationType.contractEnded &&
            item.contractId == oldContractId,
      ),
      isTrue,
    );
    final directReads = <String, String>{
      'replacement contract': await _readOutcome(
        () => db.collection('Contracts').doc(replacementId).get(),
      ),
      'replacement invoice': await _readOutcome(
        () => db.collection('Invoices').doc(replacementInvoiceId).get(),
      ),
      'replacement tenant profile': await _readOutcome(
        () => db.collection('Tenants').doc(replacementTenantId).get(),
      ),
      'replacement invoice detail': await _readOutcome(
        () => db
            .collection('InvoiceDetails')
            .doc('${replacementInvoiceId}_0')
            .get(),
      ),
    };
    expect(
      directReads.values.where((value) => value != 'permission-denied'),
      isEmpty,
      reason: 'Former Tenant Client SDK reached new Tenant data: $directReads',
    );
    expect(
      await _queryOutcome(
        () => db
            .collection('InvoiceDetails')
            .where('tenant_user_id', isEqualTo: replacementTenantUserId)
            .where('invoice_id', isEqualTo: replacementInvoiceId)
            .get(),
      ),
      'permission-denied',
      reason: 'Former Tenant queried details scoped to the replacement Tenant.',
    );
    expect(
      await _queryOutcome(
        () => db
            .collection('Invoices')
            .where('tenant_user_id', isEqualTo: replacementTenantUserId)
            .get(),
      ),
      'permission-denied',
      reason:
          'Former Tenant queried invoices scoped to the replacement Tenant.',
    );
    final authCubit = await _authCubit(auth, db);
    addTearDown(authCubit.close);
    final router = await _mountTenant(
      tester,
      db,
      auth: auth,
      authCubit: authCubit,
    );
    router.pushNamed(AppRoutes.tenantContract);
    await _pumpFor(tester, const Duration(seconds: 2));
    final oldCard = find.byWidgetPredicate(
      (widget) =>
          widget is TenantContractDetailCard &&
          widget.contract.id == oldContractId,
    );
    expect(oldCard, findsOneWidget);
    expect(
      tester.widget<TenantContractDetailCard>(oldCard).contract.contractStatus,
      TenantContractStatus.ended,
    );
    expect(find.text('Tenant Replacement Privacy Check'), findsNothing);
    expect(tester.takeException(), isNull);

    await auth.signOut();
    await auth.signInWithEmailAndPassword(
      email: replacementTenantEmail,
      password: _replacementTenantPassword,
    );
    final replacementInvoices = await FirestoreTenantBillRepository(
      db,
      auth,
    ).getInvoices(replacementTenantUserId);
    expect(
      replacementInvoices.map((item) => item.id),
      contains(replacementInvoiceId),
    );
    final replacementInvoice = await db
        .collection('Invoices')
        .doc(replacementInvoiceId)
        .get(const GetOptions(source: Source.server));
    expect(replacementInvoice.data()?['contract_id'], replacementId);
    final replacementDetails = await db
        .collection('InvoiceDetails')
        .where('tenant_user_id', isEqualTo: replacementTenantUserId)
        .where('invoice_id', isEqualTo: replacementInvoiceId)
        .get(const GetOptions(source: Source.server));
    expect(replacementDetails.docs, isNotEmpty);
    expect(
      (await db
              .collection('InvoiceDetails')
              .doc('${replacementInvoiceId}_0')
              .get(const GetOptions(source: Source.server)))
          .data()?['tenant_user_id'],
      replacementTenantUserId,
    );
    final replacementAuthCubit = await _authCubit(auth, db);
    addTearDown(replacementAuthCubit.close);
    final replacementRouter = await _mountTenant(
      tester,
      db,
      auth: auth,
      authCubit: replacementAuthCubit,
    );
    replacementRouter.pushNamed(AppRoutes.tenantBills);
    await _pumpFor(tester, const Duration(seconds: 2));
    expect(find.text('Hóa đơn tháng 01/2027'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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
  return cubit;
}

Future<NavigatorState> _mountOwner(
  WidgetTester tester,
  AuthCubit authCubit,
  OwnerContractRepository contracts,
  OwnerBillRepository bills,
  ContractTerminationApiRepository termination,
) async {
  await tester.pumpWidget(
    BlocProvider.value(
      value: authCubit,
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<OwnerContractRepository>.value(value: contracts),
          RepositoryProvider<OwnerBillRepository>.value(value: bills),
          RepositoryProvider<ContractTerminationApiRepository>.value(
            value: termination,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<NavigatorState>(find.byType(Navigator).first);
}

Future<NavigatorState> _mountTenant(
  WidgetTester tester,
  FirebaseFirestore db, {
  required FirebaseAuth auth,
  required AuthCubit authCubit,
}) async {
  await tester.pumpWidget(
    BlocProvider.value(
      value: authCubit,
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TenantBillRepository>.value(
            value: FirestoreTenantBillRepository(db, auth),
          ),
          RepositoryProvider<TenantContractRepository>.value(
            value: FirestoreTenantContractRepository(db),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<NavigatorState>(find.byType(Navigator).first);
}

Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<String> _readOutcome(
  Future<DocumentSnapshot<Map<String, dynamic>>> Function() action,
) async {
  try {
    final snapshot = await action();
    return snapshot.exists ? 'readable' : 'not-found';
  } on FirebaseException catch (error) {
    return error.code;
  }
}

Future<String> _queryOutcome(
  Future<QuerySnapshot<Map<String, dynamic>>> Function() action,
) async {
  try {
    await action();
    return 'readable';
  } on FirebaseException catch (error) {
    return error.code;
  }
}

Future<Map<String, dynamic>> _readFields(String path) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
      ),
    );
    request.headers.set('Authorization', 'Bearer owner');
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    if (response.statusCode != 200) {
      throw StateError(
        'Emulator fixture $path read failed: ${response.statusCode}.',
      );
    }
    return (jsonDecode(body) as Map<String, dynamic>)['fields']
        as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

String _string(Map<String, dynamic> fields, String key) {
  final value = (fields[key] as Map<String, dynamic>?)?['stringValue'];
  if (value is! String || value.isEmpty) {
    throw StateError('Fixture is missing $key.');
  }
  return value;
}

Future<void> _writeFields(String path, Map<String, String> fields) async {
  final client = HttpClient();
  try {
    final request = await client.patchUrl(
      Uri.parse(
        'http://127.0.0.1:$_firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
      ),
    );
    request.headers.set('Authorization', 'Bearer owner');
    request.headers.contentType = ContentType.json;
    request.write(
      jsonEncode({
        'fields': {
          for (final entry in fields.entries)
            entry.key: {'stringValue': entry.value},
        },
      }),
    );
    final response = await request.close();
    await response.drain<void>();
    if (response.statusCode != 200) {
      throw StateError('Could not save lifecycle fixture.');
    }
  } finally {
    client.close(force: true);
  }
}
