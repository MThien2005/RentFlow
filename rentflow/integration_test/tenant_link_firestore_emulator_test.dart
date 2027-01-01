import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rentflow/app/rentflow_app.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/dashboard_owner/presentation/pages/owner_dashboard_page.dart';
import 'package:rentflow/features/tenant/contract/data/repositories/firestore_tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/contract/domain/entities/tenant_active_contract.dart';
import 'package:rentflow/features/tenant/contract/domain/repositories/tenant_contract_repository.dart';
import 'package:rentflow/features/tenant/contract/presentation/widgets/tenant_contract_card.dart';
import 'package:rentflow/features/tenant/account/data/repositories/firestore_tenant_account_repository.dart';
import 'package:rentflow/features/tenant/account/domain/entities/tenant_profile.dart';
import 'package:rentflow/features/tenant/account/domain/repositories/tenant_account_repository.dart';
import 'package:rentflow/features/tenant/link/data/firestore_tenant_link_repository.dart';
import 'package:rentflow/features/tenant/link/domain/tenant_link_repository.dart';
import 'package:rentflow/features/tenant/link/presentation/tenant_link_page.dart';
import 'package:rentflow/features/tenant/dashboard/data/repositories/firestore_tenant_dashboard_repository.dart';
import 'package:rentflow/features/tenant/dashboard/domain/repositories/tenant_dashboard_repository.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/notifications/domain/repositories/notification_repository.dart';

const _project = 'demo-rentflow';
const _password = 'Tenant-link-emulator-test-42!';
const _authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const _firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);

Object _value(Object? value) {
  if (value == null) return {'nullValue': null};
  if (value is String) return {'stringValue': value};
  if (value is bool) return {'booleanValue': value};
  if (value is int) return {'integerValue': '$value'};
  if (value is double) return {'doubleValue': value};
  if (value is DateTime) {
    return {'timestampValue': value.toUtc().toIso8601String()};
  }
  if (value is Map<String, dynamic>) {
    return {
      'mapValue': {
        'fields': value.map((key, item) => MapEntry(key, _value(item))),
      },
    };
  }
  throw ArgumentError.value(value, 'value', 'Unsupported Firestore test value');
}

Future<void> _seed(
  String collection,
  String id,
  Map<String, dynamic> data,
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
    expect(response.statusCode, 200);
    await response.drain<void>();
  } finally {
    http.close();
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
    final payload =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final codes = (payload['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final code =
        codes.lastWhere((item) => item['email'] == email)['oobCode'] as String;
    await auth.applyActionCode(code);
  } finally {
    http.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('new Tenant links to Owner profile and reads its active contract', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    final app = FirebaseEnvironment.app;
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseFirestore.instanceFor(app: app);
    final authRepository = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(db),
    );
    final linkRepository = FirestoreTenantLinkRepository(db, auth);
    final contractRepository = FirestoreTenantContractRepository(db);
    await auth.signOut();
    await _seed('AuthRegistrationSettings', 'owner', {'enabled': true});
    await _seed('AuthRegistrationSettings', 'tenant', {'enabled': true});

    final ownerEmail =
        'link-owner-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await authRepository.createAccount(ownerEmail, _password);
    await authRepository.sendVerification();
    await _verifyEmail(auth, ownerEmail);
    final owner = await authRepository.completeRegistration(
      role: UserRole.owner,
      fullName: 'Owner Emulator',
      phoneNumber: '',
    );

    const tenantId = 'new-tenant-profile';
    const contractId = 'new-tenant-contract';
    final now = DateTime.now().toUtc();
    await _seed('Tenants', tenantId, {
      'tenant_id': tenantId,
      'owner_id': owner.id,
      'user_id': null,
      'full_name': 'Tenant New Profile',
      'phone_number': '0901234567',
      'phone_index_hash': sha256.convert(utf8.encode('0901234567')).toString(),
      'created_for_contract_id': contractId,
      'email': '',
      'identity_info': <String, dynamic>{},
      'link_status': 'UNLINKED',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    await _seed('Contracts', contractId, {
      'owner_id': owner.id,
      'tenant_id': tenantId,
      'representative_tenant_id': tenantId,
      'property_id': 'owner-home',
      'property_name_snapshot': 'Nhà Owner A',
      'room_id': 'A101',
      'room_number_snapshot': 'A101',
      'contract_status': 'ACTIVE',
      'move_in_date': now,
      'end_date': now.add(const Duration(days: 365)),
      'signed_at': now,
      'created_at': now,
      'monthly_rent': 3000000,
      'deposit_amount': 3000000,
    });
    final invitationCode = await linkRepository.createInvitation(tenantId);
    expect(invitationCode, isNotEmpty);
    final invitationId = sha256.convert(utf8.encode(invitationCode)).toString();
    final invitationSnapshot = await db
        .collection('TenantLinkInvitations')
        .doc(invitationId)
        .get();
    expect(invitationSnapshot.exists, isTrue);
    expect(invitationSnapshot.data(), containsPair('owner_id', owner.id));
    expect(invitationSnapshot.data(), containsPair('tenant_id', tenantId));
    expect(invitationSnapshot.data()!.containsKey('contract_id'), isFalse);
    expect(
      invitationSnapshot.data()!.keys.toSet(),
      {
        'owner_id',
        'tenant_id',
        'status',
        'created_by',
        'created_at',
        'expires_at',
      },
      reason:
          'The Production Rules allow the six-field legacy invitation schema.',
    );

    await auth.signOut();
    final tenantEmail =
        'link-tenant-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await authRepository.createAccount(tenantEmail, _password);
    await authRepository.sendVerification();
    await _verifyEmail(auth, tenantEmail);
    final tenant = await authRepository.completeRegistration(
      role: UserRole.tenant,
      fullName: 'Tenant Emulator',
      phoneNumber: '0909876543',
    );
    final accountRepository = FirestoreTenantAccountRepository(db, auth);
    final accountProfile = await accountRepository.getProfile(tenant.id);
    expect(accountProfile.fullName, 'Tenant Emulator');
    expect(accountProfile.email, tenantEmail);
    expect(accountProfile.phone, '0909876543');
    expect(accountProfile.birthDate, isNull);
    expect(accountProfile.gender, isNull);
    expect(accountProfile.notificationsEnabled, isNull);
    expect(accountProfile.extendedFieldsEditable, isFalse);
    final updatedAccount = await accountRepository.updateProfile(
      accountProfile.copyWith(
        fullName: 'Tenant Account Updated',
        phone: '0901111222',
      ),
    );
    expect(updatedAccount.fullName, 'Tenant Account Updated');
    expect(updatedAccount.phone, '0901111222');
    final reloadedAccount = await accountRepository.getProfile(tenant.id);
    expect(reloadedAccount.fullName, 'Tenant Account Updated');
    expect(reloadedAccount.phone, '0901111222');
    expect(reloadedAccount.email, tenantEmail);
    final accountDocument = await db
        .collection('Users')
        .doc(tenant.id)
        .get(const GetOptions(source: Source.server));
    expect(accountDocument.data()?['role'], 'TENANT');
    expect(accountDocument.data()?['firebase_uid'], auth.currentUser?.uid);
    final unlinkedProfiles = await db
        .collection('Tenants')
        .where('user_id', isEqualTo: tenant.id)
        .where('link_status', isEqualTo: 'LINKED')
        .get(const GetOptions(source: Source.server));
    expect(unlinkedProfiles.docs, isEmpty);
    await _seed('Tenants', tenant.id, {
      'tenant_id': tenant.id,
      'user_id': tenant.id,
      'full_name': 'Legacy Account Tenant',
      'email': tenantEmail,
      'phone_number': '0909876543',
      'identity_info': <String, dynamic>{
        'date_of_birth': DateTime.utc(1980, 1, 1),
        'gender': 'MALE',
      },
      'link_status': 'PENDING',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    final beforeLink = await contractRepository.getContracts(tenant.id);
    expect(beforeLink.hasLinkedProfile, isFalse);
    expect(beforeLink.contracts, isEmpty);
    await expectLater(
      db
          .collection('Tenants')
          .doc(tenantId)
          .get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await expectLater(
      db
          .collection('Contracts')
          .doc(contractId)
          .get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    final authCubit = AuthCubit(
      signIn: SignInWithCredentials(authRepository),
      signOut: SignOut(authRepository),
    );
    addTearDown(authCubit.close);
    await authCubit.signIn(tenantEmail, _password, UserRole.tenant);
    expect(authCubit.currentUser?.id, tenant.id);
    await tester.pumpWidget(
      RepositoryProvider<TenantAccountRepository>.value(
        value: accountRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushNamed(AppRoutes.tenantAccount),
                    child: const Text('Mở tài khoản'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở tài khoản'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Tenant Account Updated'), findsOneWidget);
    await tester.tap(find.text('Thông tin cá nhân'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Chưa cập nhật'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).first, 'Tenant UI Updated');
    await tester.enterText(find.byType(TextField).at(1), '0903333444');
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Tenant UI Updated'), findsOneWidget);
    final uiSavedAccount = await accountRepository.getProfile(tenant.id);
    expect(uiSavedAccount.fullName, 'Tenant UI Updated');
    expect(uiSavedAccount.phone, '0903333444');
    await tester.pumpWidget(
      RepositoryProvider<TenantLinkRepository>.value(
        value: linkRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: const MaterialApp(home: TenantLinkPage()),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), invitationCode);
    await tester.pump();
    await tester.tap(find.text('Gửi yêu cầu liên kết'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Đã gửi yêu cầu.'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .where(
            (text) =>
                text != null &&
                (text.contains('lỗi') ||
                    text.contains('không') ||
                    text.contains('quyền') ||
                    text.contains('yêu cầu')),
          )
          .join(' | '),
    );
    expect(await linkRepository.submitInvitation(invitationCode), isFalse);

    await auth.signOut();
    await authRepository.signIn(
      username: ownerEmail,
      password: _password,
      role: UserRole.owner,
    );
    final request = (await linkRepository.requestsForInvitation(
      invitationId,
    )).single;
    expect(request['status'], 'PENDING');
    await linkRepository.approveRequest(invitationId, tenant.id);
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    expect(await linkRepository.isTenantLinked(tenantId), isTrue);
    expect(await linkRepository.submitInvitation(invitationCode), isTrue);
    final emptyLinkedAccount = await accountRepository.getProfile(tenant.id);
    expect(emptyLinkedAccount.birthDate, isNull);
    expect(emptyLinkedAccount.gender, isNull);
    await auth.signOut();
    await authRepository.signIn(
      username: ownerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await db.collection('Tenants').doc(tenantId).update({
      'identity_info': {
        'date_of_birth': Timestamp.fromDate(DateTime(1994, 4, 3)),
        'gender': 'FEMALE',
      },
      'updated_at': FieldValue.serverTimestamp(),
    });
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final linkedAccount = await accountRepository.getProfile(tenant.id);
    expect(linkedAccount.birthDate, DateTime(1994, 4, 3));
    expect(linkedAccount.gender, TenantGender.female);
    expect(linkedAccount.extendedFieldsEditable, isFalse);
    await tester.pumpWidget(
      RepositoryProvider<TenantAccountRepository>.value(
        value: accountRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushNamed(AppRoutes.tenantAccount),
                    child: const Text('Mở tài khoản'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở tài khoản'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thông tin cá nhân'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('03/04/1994'), findsOneWidget);
    final birthControl = tester.widget<InkWell>(
      find
          .ancestor(of: find.text('03/04/1994'), matching: find.byType(InkWell))
          .first,
    );
    expect(birthControl.onTap, isNull);
    final femaleControl = tester.widget<InkWell>(
      find.ancestor(of: find.text('Nữ'), matching: find.byType(InkWell)).first,
    );
    expect(femaleControl.onTap, isNull);
    final businessProfile = await db
        .collection('Tenants')
        .doc(tenantId)
        .get(const GetOptions(source: Source.server));
    expect(businessProfile.data()?['full_name'], 'Tenant New Profile');
    expect(businessProfile.data()?['phone_number'], '0901234567');
    expect(
      businessProfile.data()?['phone_index_hash'],
      sha256.convert(utf8.encode('0901234567')).toString(),
    );
    final legacyProfile = await db
        .collection('Tenants')
        .doc(tenant.id)
        .get(const GetOptions(source: Source.server));
    expect(legacyProfile.data()?['link_status'], 'PENDING');
    expect(legacyProfile.data()?['owner_id'], isNull);
    final contracts = await contractRepository.getActiveContracts(tenant.id);
    expect(contracts.map((contract) => contract.id), [contractId]);
    expect(contracts.single.representativeTenantName, 'Tenant New Profile');
    expect(contracts.single.paymentStatus, TenantPaymentStatus.unavailable);
    expect(contracts.single.roomCode, 'Chưa có quyền xem');
    await expectLater(
      contractRepository.getContracts('other-account'),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TenantContractDetailCard(
              contract: contracts.single,
              onViewDetail: () {},
              onDownload: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hợp đồng #$contractId'), findsOneWidget);
    expect(find.text('Chưa có dữ liệu'), findsOneWidget);
    expect(find.text('Đã thanh toán'), findsNothing);

    await auth.signOut();
    final otherOwnerEmail =
        'link-other-owner-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await authRepository.createAccount(otherOwnerEmail, _password);
    await authRepository.sendVerification();
    await _verifyEmail(auth, otherOwnerEmail);
    final otherOwner = await authRepository.completeRegistration(
      role: UserRole.owner,
      fullName: 'Other Owner',
      phoneNumber: '',
    );
    const secondProfile = 'second-owner-profile';
    const secondContract = 'second-owner-contract';
    await _seed('Tenants', secondProfile, {
      'tenant_id': secondProfile,
      'owner_id': otherOwner.id,
      'user_id': null,
      'full_name': 'Second Owner Tenant',
      'phone_number': '0902222333',
      'phone_index_hash': sha256.convert(utf8.encode('0902222333')).toString(),
      'created_for_contract_id': secondContract,
      'email': '',
      'identity_info': <String, dynamic>{},
      'link_status': 'UNLINKED',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    await _seed('Contracts', secondContract, {
      'owner_id': otherOwner.id,
      'tenant_id': secondProfile,
      'representative_tenant_id': secondProfile,
      'room_id': 'B202',
      'contract_status': 'ENDED',
      'move_in_date': now,
      'end_date': now.add(const Duration(days: 365)),
      'signed_at': now,
      'created_at': now,
      'monthly_rent': 5600000,
      'deposit_amount': 5600000,
    });
    final secondCode = await linkRepository.createInvitation(secondProfile);
    final secondInvitation = sha256.convert(utf8.encode(secondCode)).toString();
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    expect(await linkRepository.submitInvitation(secondCode), isFalse);
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await linkRepository.approveRequest(secondInvitation, tenant.id);
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final partialAccount = await accountRepository.getProfile(tenant.id);
    expect(partialAccount.birthDate, DateTime(1994, 4, 3));
    expect(partialAccount.gender, TenantGender.female);
    await expectLater(
      accountRepository.getProfile('other-account'),
      throwsA(isA<TenantProfileException>()),
    );
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await db.collection('Tenants').doc(secondProfile).update({
      'identity_info': {
        'date_of_birth': Timestamp.fromDate(DateTime(1994, 4, 3)),
        'gender': 'FEMALE',
      },
      'updated_at': FieldValue.serverTimestamp(),
    });
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final matchingAccount = await accountRepository.getProfile(tenant.id);
    expect(matchingAccount.birthDate, DateTime(1994, 4, 3));
    expect(matchingAccount.gender, TenantGender.female);
    expect(matchingAccount.birthDateConflict, isFalse);
    expect(matchingAccount.genderConflict, isFalse);
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await db.collection('Tenants').doc(secondProfile).update({
      'identity_info': {
        'date_of_birth': Timestamp.fromDate(DateTime(1995, 5, 4)),
        'gender': 'FEMALE',
      },
      'updated_at': FieldValue.serverTimestamp(),
    });
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final dateConflictAccount = await accountRepository.getProfile(tenant.id);
    expect(dateConflictAccount.birthDate, isNull);
    expect(dateConflictAccount.birthDateConflict, isTrue);
    expect(dateConflictAccount.gender, TenantGender.female);
    expect(dateConflictAccount.genderConflict, isFalse);
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await db.collection('Tenants').doc(secondProfile).update({
      'identity_info': {
        'date_of_birth': Timestamp.fromDate(DateTime(1995, 5, 4)),
        'gender': 'MALE',
      },
      'updated_at': FieldValue.serverTimestamp(),
    });
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final conflictingAccount = await accountRepository.getProfile(tenant.id);
    expect(conflictingAccount.birthDate, isNull);
    expect(conflictingAccount.gender, isNull);
    expect(conflictingAccount.birthDateConflict, isTrue);
    expect(conflictingAccount.genderConflict, isTrue);
    await tester.pumpWidget(
      RepositoryProvider<TenantAccountRepository>.value(
        value: accountRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushNamed(AppRoutes.tenantAccount),
                    child: const Text('Mở tài khoản'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở tài khoản'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thông tin cá nhân'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Thông tin không thống nhất'), findsNWidgets(2));
    final savedWithConflict = await accountRepository.updateProfile(
      conflictingAccount.copyWith(fullName: 'Tenant Conflict Verified'),
    );
    expect(savedWithConflict.birthDateConflict, isTrue);
    expect(savedWithConflict.genderConflict, isTrue);
    final userData = (await db.collection('Users').doc(tenant.id).get())
        .data()!;
    expect(userData.containsKey('date_of_birth'), isFalse);
    expect(userData.containsKey('gender'), isFalse);
    final overview = await contractRepository.getContracts(tenant.id);
    expect(overview.hasLinkedProfile, isTrue);
    expect(overview.contracts.map((item) => item.id).toSet(), {
      contractId,
      secondContract,
    });
    expect(
      overview.contracts
          .singleWhere((item) => item.id == secondContract)
          .contractStatus,
      TenantContractStatus.ended,
    );
    expect(
      await contractRepository.getActiveContracts(tenant.id),
      hasLength(1),
    );
    await tester.pumpWidget(
      RepositoryProvider<TenantContractRepository>.value(
        value: contractRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushNamed(AppRoutes.tenantContract),
                    child: const Text('Mở hợp đồng'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở hợp đồng'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Hợp đồng #$contractId'), findsOneWidget);
    expect(find.text('Hợp đồng #$secondContract'), findsOneWidget);
    expect(find.text('Đã kết thúc'), findsOneWidget);
    expect(find.text('Liên kết hợp đồng mới'), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.text('Xem chi tiết').first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem chi tiết').first);
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết hợp đồng'), findsOneWidget);

    // A second profile for this same Owner can be linked without replacing
    // the first profile. Both active contracts should be available on home.
    const sameOwnerProfile = 'same-owner-second-profile';
    const sameOwnerContract = 'same-owner-second-active-contract';
    await auth.signOut();
    await authRepository.signIn(
      username: ownerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await _seed('Tenants', sameOwnerProfile, {
      'tenant_id': sameOwnerProfile,
      'owner_id': owner.id,
      'user_id': null,
      'full_name': 'Tenant Same Owner Second Profile',
      'phone_number': '0903333444',
      'phone_index_hash': sha256.convert(utf8.encode('0903333444')).toString(),
      'created_for_contract_id': sameOwnerContract,
      'email': '',
      'identity_info': <String, dynamic>{},
      'link_status': 'UNLINKED',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    await _seed('Contracts', sameOwnerContract, {
      'owner_id': owner.id,
      'tenant_id': sameOwnerProfile,
      'representative_tenant_id': sameOwnerProfile,
      'property_id': 'same-owner-property',
      'property_name_snapshot': 'Nhà Owner A',
      'room_id': 'same-owner-room',
      'room_number_snapshot': 'A202',
      'contract_status': 'ACTIVE',
      'move_in_date': now,
      'end_date': now.add(const Duration(days: 365)),
      'signed_at': now,
      'created_at': now,
      'monthly_rent': 4200000,
      'deposit_amount': 4200000,
    });
    final sameOwnerCode = await linkRepository.createInvitation(
      sameOwnerProfile,
    );
    final sameOwnerInvitation = sha256
        .convert(utf8.encode(sameOwnerCode))
        .toString();
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    expect(await linkRepository.submitInvitation(sameOwnerCode), isFalse);
    await auth.signOut();
    await authRepository.signIn(
      username: ownerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await linkRepository.approveRequest(sameOwnerInvitation, tenant.id);
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );

    // A third profile belongs to another Owner, while the prior profile from
    // that Owner remains historical. Linking it must preserve all history and
    // add a separate active context to the dashboard.
    const crossOwnerActiveProfile = 'cross-owner-active-profile';
    const crossOwnerActiveContract = 'cross-owner-active-contract';
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await _seed('Tenants', crossOwnerActiveProfile, {
      'tenant_id': crossOwnerActiveProfile,
      'owner_id': otherOwner.id,
      'user_id': null,
      'full_name': 'Tenant Cross Owner Active Profile',
      'phone_number': '0904444555',
      'phone_index_hash': sha256.convert(utf8.encode('0904444555')).toString(),
      'created_for_contract_id': crossOwnerActiveContract,
      'email': '',
      'identity_info': <String, dynamic>{},
      'link_status': 'UNLINKED',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    await _seed('Contracts', crossOwnerActiveContract, {
      'owner_id': otherOwner.id,
      'tenant_id': crossOwnerActiveProfile,
      'representative_tenant_id': crossOwnerActiveProfile,
      'property_id': 'cross-owner-property',
      'property_name_snapshot': 'Nhà Owner B',
      'room_id': 'cross-owner-room',
      'room_number_snapshot': 'B303',
      'contract_status': 'ACTIVE',
      'move_in_date': now,
      'end_date': now.add(const Duration(days: 365)),
      'signed_at': now,
      'created_at': now,
      'monthly_rent': 4800000,
      'deposit_amount': 4800000,
    });
    final crossOwnerCode = await linkRepository.createInvitation(
      crossOwnerActiveProfile,
    );
    final crossOwnerInvitation = sha256
        .convert(utf8.encode(crossOwnerCode))
        .toString();
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    expect(await linkRepository.submitInvitation(crossOwnerCode), isFalse);
    await auth.signOut();
    await authRepository.signIn(
      username: otherOwnerEmail,
      password: _password,
      role: UserRole.owner,
    );
    await linkRepository.approveRequest(crossOwnerInvitation, tenant.id);
    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );

    final dashboardRepository = FirestoreTenantDashboardRepository(db);
    final dashboards = await dashboardRepository.getDashboards(tenant.id);
    expect(dashboards.map((dashboard) => dashboard.contract.id).toSet(), {
      contractId,
      sameOwnerContract,
      crossOwnerActiveContract,
    });
    await tester.pumpWidget(
      RepositoryProvider<TenantDashboardRepository>.value(
        value: dashboardRepository,
        child: RepositoryProvider<NotificationRepository>.value(
          value: FirestoreNotificationRepository(db, auth),
          child: BlocProvider.value(
            value: authCubit,
            child: MaterialApp(
              onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
              initialRoute: AppRoutes.tenantHome,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('tenant-active-contract-selector')),
      findsOneWidget,
    );
    expect(find.text('Phòng ${dashboards.first.room.number}'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('tenant-active-contract-selector')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhà Owner B · Phòng B303').last);
    await tester.pumpAndSettle();
    expect(find.text('Phòng B303'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final allContracts = await contractRepository.getContracts(tenant.id);
    expect(allContracts.contracts.map((contract) => contract.id).toSet(), {
      contractId,
      secondContract,
      sameOwnerContract,
      crossOwnerActiveContract,
    });
    expect(
      (await contractRepository.getActiveContracts(
        tenant.id,
      )).map((contract) => contract.id).toSet(),
      {contractId, sameOwnerContract, crossOwnerActiveContract},
    );
    await tester.pumpWidget(
      RepositoryProvider<TenantContractRepository>.value(
        value: contractRepository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            initialRoute: AppRoutes.tenantContract,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    for (final id in [
      contractId,
      secondContract,
      sameOwnerContract,
      crossOwnerActiveContract,
    ]) {
      expect(find.text('Hợp đồng #$id'), findsOneWidget);
    }
    expect(find.text('Liên kết hợp đồng mới'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await auth.signOut();
  });

  testWidgets('Tenant Linking resolves distinct Auth and Users identifiers', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    final app = FirebaseEnvironment.app;
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseFirestore.instanceFor(app: app);
    await auth.signOut();
    await _seed('AuthRegistrationSettings', 'owner', {'enabled': true});
    await _seed('AuthRegistrationSettings', 'tenant', {'enabled': true});
    final authRepository = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(db),
    );
    final ownerEmail =
        'mapped-owner-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await authRepository.createAccount(ownerEmail, _password);
    await authRepository.sendVerification();
    await _verifyEmail(auth, ownerEmail);
    final owner = await authRepository.completeRegistration(
      role: UserRole.owner,
      fullName: 'Mapped Owner',
      phoneNumber: '',
    );

    const tenantId = 'mapped-business-tenant';
    const contractId = 'mapped-business-contract';
    final now = DateTime.now().toUtc();
    await _seed('Tenants', tenantId, {
      'tenant_id': tenantId,
      'owner_id': owner.id,
      'user_id': null,
      'full_name': 'Mapped Business Profile',
      'phone_number': '0901111222',
      'identity_info': <String, dynamic>{
        'date_of_birth': DateTime.utc(1996, 6, 7),
        'gender': 'MALE',
      },
      'link_status': 'UNLINKED',
      'linked_at': null,
      'linked_by': null,
      'created_at': now,
      'updated_at': now,
    });
    await _seed('Contracts', contractId, {
      'owner_id': owner.id,
      'tenant_id': tenantId,
      'representative_tenant_id': tenantId,
      'room_id': 'Mapped Room',
      'contract_status': 'ACTIVE',
      'move_in_date': now,
      'end_date': now.add(const Duration(days: 365)),
      'signed_at': now,
      'created_at': now,
      'monthly_rent': 3000000,
      'deposit_amount': 3000000,
    });
    final linkRepository = FirestoreTenantLinkRepository(db, auth);
    final invitationCode = await linkRepository.createInvitation(tenantId);
    final invitationId = sha256.convert(utf8.encode(invitationCode)).toString();

    await auth.signOut();
    final tenantEmail =
        'mapped-tenant-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: tenantEmail,
      password: _password,
    );
    await auth.currentUser!.sendEmailVerification();
    await _verifyEmail(auth, tenantEmail);
    final firebaseUid = auth.currentUser!.uid;
    final userDocumentId = 'tenant-user-$firebaseUid';
    final userId = 'account-$firebaseUid';
    await _seed('Users', userDocumentId, {
      'user_id': userId,
      'firebase_uid': firebaseUid,
      'full_name': 'Mapped Tenant Account',
      'email': tenantEmail,
      'phone_number': '0902222333',
      'role': 'TENANT',
      'account_status': 'ACTIVE',
      'created_at': now,
      'updated_at': now,
    });
    await _seed('AuthUidMappings', firebaseUid, {
      'user_document_id': userDocumentId,
      'user_id': userId,
      'created_at': now,
    });
    final tenant = await authRepository.loadProfile();
    expect(tenant.id, userDocumentId);
    expect(await linkRepository.submitInvitation(invitationCode), isFalse);

    await auth.signOut();
    await authRepository.signIn(
      username: ownerEmail,
      password: _password,
      role: UserRole.owner,
    );
    final request = (await linkRepository.requestsForInvitation(
      invitationId,
    )).single;
    expect(request['id'], firebaseUid);
    expect(request['user_document_id'], userDocumentId);
    await linkRepository.approveRequest(invitationId, firebaseUid);

    await auth.signOut();
    await authRepository.signIn(
      username: tenantEmail,
      password: _password,
      role: UserRole.tenant,
    );
    final account = await FirestoreTenantAccountRepository(
      db,
      auth,
    ).getProfile(tenant.id);
    expect(account.fullName, 'Mapped Tenant Account');
    expect(account.birthDate, DateTime(1996, 6, 7));
    expect(account.gender, TenantGender.male);
    final linked = await db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .get(const GetOptions(source: Source.server));
    expect(linked.docs.map((doc) => doc.id), [tenantId]);
    expect(
      await FirestoreTenantContractRepository(db).getContracts(tenant.id),
      isA<TenantContractsOverview>(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await auth.signOut();
  });

  testWidgets('unlinked Tenant can sign out after Firebase restores session', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
    await auth.signOut();
    await _seed('AuthRegistrationSettings', 'tenant', {'enabled': true});
    FirebaseAuthRepository repository() => FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(db),
    );
    final setup = repository();
    final email =
        'signout-tenant-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await setup.createAccount(email, _password);
    await setup.sendVerification();
    await _verifyEmail(auth, email);
    await setup.completeRegistration(
      role: UserRole.tenant,
      fullName: 'Tenant Logout',
      phoneNumber: '0909876543',
    );
    final restored = repository();
    await tester.pumpWidget(RentFlowApp(authRepository: restored));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(
      find.text('Tài khoản của bạn chưa có hồ sơ thuê được liên kết.'),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Cá nhân'),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Tenant Logout'), findsOneWidget);
    expect(find.text('Đăng xuất'), findsOneWidget);
    final cubit = tester.element(find.text('Đăng xuất')).read<AuthCubit>();
    await tester.tap(find.text('Đăng xuất'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(auth.currentUser, isNull);
    expect(restored.currentUser, isNull);
    expect(cubit.currentUser, isNull);
    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(find.text('Cá nhân'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(RentFlowApp(authRepository: repository()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(auth.currentUser, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Owner can still sign out with Firebase Auth', (tester) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final db = FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app);
    await auth.signOut();
    await _seed('AuthRegistrationSettings', 'owner', {'enabled': true});
    final setup = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(db),
    );
    final email =
        'signout-owner-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await setup.createAccount(email, _password);
    await setup.sendVerification();
    await _verifyEmail(auth, email);
    await setup.completeRegistration(
      role: UserRole.owner,
      fullName: 'Owner Logout',
      phoneNumber: '',
    );
    final restored = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(db),
    );
    await tester.pumpWidget(RentFlowApp(authRepository: restored));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(OwnerDashboardPage), findsOneWidget);
    Navigator.of(
      tester.element(find.byType(OwnerDashboardPage)),
    ).pushNamed(AppRoutes.profile);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Đăng xuất'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng xuất'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(auth.currentUser, isNull);
    expect(restored.currentUser, isNull);
    expect(find.text('Chào mừng!'), findsOneWidget);
    expect(find.byType(OwnerDashboardPage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
