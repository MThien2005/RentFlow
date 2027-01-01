import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/contract/data/repositories/firestore_owner_contract_repository.dart';
import 'package:rentflow/features/contract/data/datasources/contract_termination_api_data_source.dart';
import 'package:rentflow/features/contract/data/repositories/hybrid_contract_termination_repository.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/contract_termination_api_repository.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/presentation/bloc/contract_termination_cubit.dart';
import 'package:rentflow/features/contract/presentation/pages/contract_termination_page.dart';
import 'package:rentflow/features/property/data/repositories/firestore_property_repository.dart';
import 'package:rentflow/features/property/presentation/bloc/property_cubit.dart';
import 'package:rentflow/features/property/presentation/pages/property_detail_page.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/firestore_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/room/presentation/pages/room_detail_page.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/tenant/link/data/firestore_tenant_link_repository.dart';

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
  testWidgets('Firestore creates linked contracts and reuses an owner tenant', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators ||
        !const bool.fromEnvironment('CONTRACT_ROOM_LOCKS')) {
      fail('This test requires both Emulator and contract lock flags.');
    }
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final runId = DateTime.now().microsecondsSinceEpoch.toString();
    final propertyId = 'contract-home-$runId';
    final otherPropertyId = 'contract-other-home-$runId';
    final email = 'contract-$runId@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: email,
      password: 'Test-only-password-42!',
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
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final codes = (payload['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    await auth.applyActionCode(
      codes.lastWhere((item) => item['email'] == email)['oobCode'] as String,
    );
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final uid = auth.currentUser!.uid;

    Future<void> seed(String path, Map<String, dynamic> fields) async {
      final request = await http.patchUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'fields': fields}));
      final response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
    }

    Future<Map<String, dynamic>> inspect(String path) async {
      final request = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      final response = await request.close();
      expect(response.statusCode, 200);
      final payload = jsonDecode(await utf8.decodeStream(response));
      return (payload as Map<String, dynamic>)['fields']
          as Map<String, dynamic>;
    }

    Map<String, String> string(String value) => {'stringValue': value};
    await seed('Users/$uid', {
      'user_id': string(uid),
      'firebase_uid': string(uid),
      'email': string(email),
      'full_name': string('Contract Test Owner'),
      'phone_number': string('0900000000'),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$uid', {
      'user_id': string(uid),
      'user_document_id': string(uid),
    });
    await seed('Properties/$propertyId', {
      'owner_id': string(uid),
      'property_name': string('Nhà thử'),
      'address': string('Địa chỉ'),
      'property_status': string('ACTIVE'),
    });
    await seed('Properties/$otherPropertyId', {
      'owner_id': string(uid),
      'property_name': string('Nhà khác'),
      'address': string('Địa chỉ khác'),
      'property_status': string('ACTIVE'),
    });
    final rooms = FirestoreRoomDataSource(firestore, auth);
    final repository = FirestoreOwnerContractRepository(firestore, auth, rooms);
    if (const bool.fromEnvironment('CONTRACT_RULES_BASELINE')) {
      await expectLater(
        repository.findTenantByPhone('0901234567'),
        throwsA(
          isA<ContractFirestoreOperationException>()
              .having(
                (error) => error.operation,
                'operation',
                'Đọc chỉ mục người thuê',
              )
              .having((error) => error.code, 'code', 'permission-denied'),
        ),
      );
      await seed('Rooms/baseline-room', {
        'property_id': string(propertyId),
        'room_number': string('B01'),
        'area': {'integerValue': '20'},
        'base_rent': {'integerValue': '1000000'},
        'room_status': string('AVAILABLE'),
        'note': string(''),
      });
      await expectLater(
        repository.createContract(
          ContractDraft(
            propertyId: propertyId,
            roomId: 'baseline-room',
            tenantName: 'Test Tenant',
            tenantPhone: '0901234567',
            endDate: DateTime.now().add(const Duration(days: 365)),
            monthlyRent: 1000000,
            depositAmount: 500000,
            note: '',
          ),
        ),
        throwsA(
          isA<ContractFirestoreOperationException>()
              .having(
                (error) => error.operation,
                'operation',
                'Đọc chỉ mục người thuê',
              )
              .having((error) => error.code, 'code', 'permission-denied'),
        ),
      );
      final room = await firestore
          .collection('Rooms')
          .doc('baseline-room')
          .get();
      expect(room.data()!['room_status'], 'AVAILABLE');
      return;
    }
    String phoneHash(String phone) =>
        sha256.convert(utf8.encode(phone)).toString();
    Future<void> seedIndex(String phone, String tenantId) => seed(
      'OwnerTenantPhoneIndexes/$uid/phones/${phoneHash(phone)}',
      {'tenant_id': string(tenantId)},
    );
    await seedIndex('0901111111', 'missing-person');
    await seed('Tenants/foreign-person', {
      'tenant_id': string('foreign-person'),
      'owner_id': string('different-owner'),
      'full_name': string('Foreign Tenant'),
      'phone_number': string('0902222222'),
    });
    await seedIndex('0902222222', 'foreign-person');
    for (final phone in ['0901111111', '0902222222']) {
      await expectLater(
        repository.findTenantByPhone(phone),
        throwsA(
          isA<ContractFirestoreOperationException>()
              .having(
                (error) => error.operation,
                'operation',
                'Đọc hồ sơ người thuê',
              )
              .having((error) => error.code, 'code', 'permission-denied'),
        ),
      );
    }
    await seed(
      'OwnerTenantPhoneIndexes/$uid/phones/${phoneHash('0906666666')}',
      {'tenant_id': string('invalid/id')},
    );
    await expectLater(
      repository.findTenantByPhone('0906666666'),
      throwsA(isA<FormatException>()),
    );
    await seed('Tenants/wrong-hash', {
      'tenant_id': string('wrong-hash'),
      'owner_id': string(uid),
      'full_name': string('Wrong Hash'),
      'phone_number': string('0908888888'),
      'phone_index_hash': string('f' * 64),
    });
    await seedIndex('0908888888', 'wrong-hash');
    await expectLater(
      repository.findTenantByPhone('0908888888'),
      throwsA(isA<FormatException>()),
    );
    await seed('Tenants/owned-unindexed', {
      'tenant_id': string('owned-unindexed'),
      'owner_id': string(uid),
      'full_name': string('Unindexed'),
      'phone_number': string('0903333333'),
    });
    await expectLater(
      repository.findTenantByPhone('0903333333'),
      throwsA(isA<StateError>()),
    );
    for (final id in ['duplicate-a', 'duplicate-b']) {
      await seed('Tenants/$id', {
        'tenant_id': string(id),
        'owner_id': string(uid),
        'full_name': string(id),
        'phone_number': string('0904444444'),
        'phone_index_hash': string(phoneHash('0904444444')),
      });
    }
    await seedIndex('0904444444', 'duplicate-a');
    await expectLater(
      repository.findTenantByPhone('0904444444'),
      throwsA(isA<StateError>()),
    );
    Future<RoomRecord> addRoom(String code) => rooms.addRoom(
      code: code,
      propertyId: propertyId,
      floor: 0,
      areaSqm: 20,
      rentVnd: 1000000,
      type: '',
    );
    final firstRoom = await addRoom('A01');
    final secondRoom = await addRoom('A02');
    final emptyDetail = await rooms.loadTenancy(
      (await rooms.getInventory()).detailFor(firstRoom.id)!,
    );
    expect(emptyDetail.tenancyDataAvailable, isTrue);
    expect(emptyDetail.contract, isNull);
    expect(emptyDetail.canCreateTenancy, isTrue);
    expect(await repository.findTenantByPhone('0901234567'), isNull);
    ContractDraft draft(RoomRecord room, {String? reuse}) => ContractDraft(
      propertyId: propertyId,
      roomId: room.id,
      tenantName: 'Nguyen Van A',
      tenantPhone: '0901234567',
      endDate: DateTime.now().add(const Duration(days: 365)),
      monthlyRent: 1200000,
      depositAmount: 500000,
      note: '',
      reuseTenantId: reuse,
    );
    final firstId = await repository.createContract(draft(firstRoom));
    final createdTenant = await repository.findTenantByPhone('0901234567');
    expect(createdTenant, isNotNull);
    final tenantDocument =
        (await firestore.collection('Tenants').doc(createdTenant!.id).get())
            .data()!;
    expect(tenantDocument['tenant_id'], createdTenant.id);
    expect(tenantDocument['owner_id'], uid);
    expect(tenantDocument['user_id'], isNull);
    expect(tenantDocument['link_status'], 'UNLINKED');
    expect(tenantDocument['linked_at'], isNull);
    expect(tenantDocument['linked_by'], isNull);
    expect(tenantDocument['phone_index_hash'], phoneHash('0901234567'));
    Future<RoomDetail> firstDetail() async => rooms.loadTenancy(
      (await rooms.getInventory()).detailFor(firstRoom.id)!,
    );
    final activeDetail = await firstDetail();
    expect(activeDetail.contract?.id, firstId);
    expect(activeDetail.contract?.monthlyRentVnd, 1200000);
    expect(activeDetail.tenant?.id, createdTenant.id);
    expect(activeDetail.tenant?.linkState, TenantLinkState.unknown);
    expect(activeDetail.canCreateTenancy, isFalse);
    final inviteId = sha256.convert(utf8.encode('invite-$runId')).toString();
    await seed('TenantLinkInvitations/$inviteId', {
      'owner_id': string(uid),
      'tenant_id': string(createdTenant.id),
      'contract_id': string(firstId),
      'status': string('CLAIMED'),
      'requested_by': string('test-tenant-user'),
      'expires_at': {
        'timestampValue': DateTime.now()
            .add(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
      },
    });
    await seed('TenantLinkInvitations/$inviteId/requests/test-tenant-user', {
      'firebase_uid': string('test-tenant-user'),
      // Owner approval stores the Users document ID from the verified request
      // on the business Tenant profile. Keep the fixture aligned with the
      // current Tenant Linking request schema.
      'user_document_id': string('test-tenant-user-document'),
      'status': string('PENDING'),
    });
    expect((await firstDetail()).tenant?.linkState, TenantLinkState.pending);
    await FirestoreTenantLinkRepository(
      firestore,
      auth,
    ).approveRequest(inviteId, 'test-tenant-user');
    expect((await firstDetail()).tenant?.linkState, TenantLinkState.linked);
    final roomCubit = RoomCubit(FirestoreRoomRepository(rooms));
    Object? openedContract;
    await tester.pumpWidget(
      BlocProvider.value(
        value: roomCubit,
        child: MaterialApp(
          home: RoomDetailPage(roomId: firstRoom.id),
          onGenerateRoute: (settings) {
            if (settings.name != AppRoutes.contractDetails) return null;
            openedContract = settings.arguments;
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Hợp đồng được chọn')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nguyen Van A'), findsOneWidget);
    expect(find.textContaining('Đã liên kết RentFlow'), findsOneWidget);
    expect(find.text('1.200.000 đ/tháng'), findsOneWidget);
    expect(find.text(firstId), findsOneWidget);
    await tester.ensureVisible(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle();
    expect(openedContract, firstId);
    await tester.pumpWidget(const SizedBox.shrink());
    await roomCubit.close();
    final match = await repository.findTenantByPhone('0901234567');
    expect(match, isNotNull);
    final secondId = await repository.createContract(
      draft(secondRoom, reuse: match!.id),
    );
    final directory = await repository.getDirectory();
    expect(directory.contracts.map((item) => item.contractId).toSet(), {
      firstId,
      secondId,
    });
    expect(
      directory.contracts.every((item) => item.tenantName == 'Nguyen Van A'),
      isTrue,
    );
    final propertyCubit = PropertyCubit(FirestorePropertyRepository(rooms));
    final propertyRoomCubit = RoomCubit(FirestoreRoomRepository(rooms));
    Object? openedPropertyContract;
    await tester.pumpWidget(
      RepositoryProvider<OwnerContractRepository>.value(
        value: repository,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: propertyCubit),
            BlocProvider.value(value: propertyRoomCubit),
          ],
          child: MaterialApp(
            home: PropertyDetailPage(propertyId: propertyId),
            onGenerateRoute: (settings) {
              if (settings.name != AppRoutes.contractDetails) return null;
              openedPropertyContract = settings.arguments;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Hợp đồng nhà trọ')),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Hợp đồng').first);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text(firstId), findsOneWidget);
    expect(find.text(secondId), findsOneWidget);
    expect(find.text('1.200.000 đ/tháng'), findsNWidgets(2));
    await tester.tap(find.text(firstId));
    await tester.pumpAndSettle();
    expect(openedPropertyContract, firstId);
    await tester.pumpWidget(const SizedBox.shrink());
    await propertyCubit.close();
    await propertyRoomCubit.close();
    expect((await repository.getContract(firstId))!.roomId, firstRoom.id);
    expect(
      (await rooms.getInventory()).rooms.every(
        (room) => room.status == RoomStatus.occupied,
      ),
      isTrue,
    );
    await expectLater(
      repository.createContract(draft(firstRoom, reuse: match.id)),
      throwsA(anything),
    );
    expect((await repository.getDirectory()).contracts.length, 2);

    final thirdRoom = await addRoom('A03');
    await expectLater(
      repository.createContract(
        ContractDraft(
          propertyId: propertyId,
          roomId: thirdRoom.id,
          tenantName: 'Second Profile',
          tenantPhone: '0903333333',
          endDate: DateTime.now().add(const Duration(days: 365)),
          monthlyRent: 1000000,
          depositAmount: 500000,
          note: '',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      (await firestore.collection('Rooms').doc(thirdRoom.id).get())
          .data()!['room_status'],
      'AVAILABLE',
    );
    expect(
      (await firestore
              .collection('OwnerTenantPhoneIndexes')
              .doc(uid)
              .collection('phones')
              .doc(phoneHash('0903333333'))
              .get())
          .exists,
      isFalse,
    );
    expect(
      (await firestore.collection('ContractRoomLocks').doc(thirdRoom.id).get())
          .data()!['contract_id'],
      isNull,
    );
    expect(
      (await firestore
              .collection('Contracts')
              .where('room_id', isEqualTo: thirdRoom.id)
              .get())
          .docs,
      isEmpty,
    );

    final raceRooms = [await addRoom('R01'), await addRoom('R02')];
    Future<(String?, Object?)> attempt(RoomRecord room) async {
      try {
        return (
          await repository.createContract(
            ContractDraft(
              propertyId: propertyId,
              roomId: room.id,
              tenantName: 'Race Tenant',
              tenantPhone: '0907777777',
              endDate: DateTime.now().add(const Duration(days: 365)),
              monthlyRent: 1000000,
              depositAmount: 500000,
              note: '',
            ),
          ),
          null,
        );
      } catch (error) {
        return (null, error);
      }
    }

    final results = await Future.wait(raceRooms.map(attempt));
    expect(results.where((result) => result.$1 != null), hasLength(1));
    expect(
      results.where((result) => result.$2 is StateError),
      hasLength(1),
      reason:
          'Concurrent errors: ${results.map((result) => result.$2).toList()}',
    );
    final tenants = await firestore
        .collection('Tenants')
        .where('owner_id', isEqualTo: uid)
        .get();
    expect(
      tenants.docs.where((doc) => doc.data()['phone_number'] == '0907777777'),
      hasLength(1),
    );
    final raceIndex = await firestore
        .collection('OwnerTenantPhoneIndexes')
        .doc(uid)
        .collection('phones')
        .doc(phoneHash('0907777777'))
        .get();
    final raceTenant = tenants.docs.singleWhere(
      (doc) => doc.data()['phone_number'] == '0907777777',
    );
    expect(raceIndex.data()!['tenant_id'], raceTenant.id);
    final raceStatuses = await Future.wait(
      raceRooms.map((room) => firestore.collection('Rooms').doc(room.id).get()),
    );
    expect(raceStatuses.map((room) => room.data()!['room_status']).toSet(), {
      'AVAILABLE',
      'OCCUPIED',
    });
    await seed('Rooms/no-lock', {
      'property_id': string(propertyId),
      'room_number': string('M01'),
      'area': {'integerValue': '20'},
      'base_rent': {'integerValue': '1000000'},
      'room_status': string('OCCUPIED'),
      'note': string(''),
    });
    final inconsistent = await rooms.loadTenancy(
      (await rooms.getInventory()).detailFor('no-lock')!,
    );
    expect(inconsistent.tenancyInconsistent, isTrue);
    expect(inconsistent.canCreateTenancy, isFalse);
    await seed('Contracts/previous-history', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(firstRoom.id),
      'tenant_id': string(createdTenant.id),
      'contract_status': string('ENDED'),
    });
    expect((await firstDetail()).contract?.id, firstId);
    await seed('Rooms/ended-room', {
      'property_id': string(propertyId),
      'room_number': string('E01'),
      'area': {'integerValue': '20'},
      'base_rent': {'integerValue': '1000000'},
      'room_status': string('AVAILABLE'),
      'note': string(''),
    });
    await seed('ContractRoomLocks/ended-room', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string('ended-room'),
      'contract_id': string('ended-contract'),
    });
    await seed('Contracts/ended-contract', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string('ended-room'),
      'tenant_id': string(createdTenant.id),
      'representative_tenant_id': string(createdTenant.id),
      'contract_status': string('ENDED'),
      'start_date': {
        'timestampValue': DateTime.now()
            .subtract(const Duration(days: 30))
            .toUtc()
            .toIso8601String(),
      },
      'end_date': {
        'timestampValue': DateTime.now()
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
      },
      'monthly_rent': {'integerValue': '1200000'},
      'deposit_amount': {'integerValue': '500000'},
    });
    final ended = await rooms.loadTenancy(
      (await rooms.getInventory()).detailFor('ended-room')!,
    );
    expect(ended.contract, isNull);
    expect(ended.canCreateTenancy, isTrue);
    await seed('Rooms/mismatched-room', {
      'property_id': string(propertyId),
      'room_number': string('M02'),
      'area': {'integerValue': '20'},
      'base_rent': {'integerValue': '1000000'},
      'room_status': string('AVAILABLE'),
      'note': string(''),
    });
    await seed('ContractRoomLocks/mismatched-room', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string('mismatched-room'),
      'contract_id': string(firstId),
    });
    final mismatch = await rooms.loadTenancy(
      (await rooms.getInventory()).detailFor('mismatched-room')!,
    );
    expect(mismatch.tenancyInconsistent, isTrue);
    expect(mismatch.canCreateTenancy, isFalse);
    await firestore.disableNetwork();
    try {
      await expectLater(firstDetail(), throwsA(isA<FirebaseException>()));
    } finally {
      await firestore.enableNetwork();
    }
    final terminationDraft = ContractTerminationDraft(
      contractId: secondId,
      actualEndDate: DateTime.now(),
      reason: 'Kết thúc thỏa thuận',
      note: '',
      depositReceivedAmount: 500000,
      depositDeductionAmount: 500000,
      depositDeductionReason: 'Khấu trừ theo thỏa thuận',
      depositRefundConfirmed: false,
      settlementNote: 'Đã khấu trừ toàn bộ tiền cọc.',
      finalInvoiceDecision: 'NO_ADDITIONAL_INVOICE',
    );
    final finalInvoiceId = 'termination-final-invoice-$runId';
    await seed('Invoices/$finalInvoiceId', {
      'invoice_id': string(finalInvoiceId),
      'contract_id': string(secondId),
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(secondRoom.id),
      'tenant_id': string(createdTenant.id),
      'billing_period': string('12/2026'),
      'issued_at': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
      'due_date': {
        'timestampValue': DateTime.now()
            .add(const Duration(days: 14))
            .toUtc()
            .toIso8601String(),
      },
      'total_amount': {'integerValue': '750000'},
      'paid_amount': {'integerValue': '250000'},
      'remaining_amount': {'integerValue': '500000'},
      'invoice_status': string('PARTIALLY_PAID'),
    });
    await expectLater(
      repository.terminateContract(terminationDraft),
      throwsA(isA<StateError>()),
    );
    expect(
      (await firestore.collection('Rooms').doc(secondRoom.id).get())
          .data()!['room_status'],
      'OCCUPIED',
    );
    await seed('Invoices/$finalInvoiceId', {
      'invoice_id': string(finalInvoiceId),
      'contract_id': string(secondId),
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(secondRoom.id),
      'tenant_id': string(createdTenant.id),
      'billing_period': string('12/2026'),
      'issued_at': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
      'due_date': {
        'timestampValue': DateTime.now()
            .add(const Duration(days: 14))
            .toUtc()
            .toIso8601String(),
      },
      'total_amount': {'integerValue': '750000'},
      'paid_amount': {'integerValue': '750000'},
      'remaining_amount': {'integerValue': '0'},
      'invoice_status': string('PAID'),
    });
    final paidTransactionId = 'termination-paid-payment-$runId';
    await seed('PaymentTransactions/$paidTransactionId', {
      'transaction_id': string(paidTransactionId),
      'invoice_id': string(finalInvoiceId),
      'contract_id': string(secondId),
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(secondRoom.id),
      'tenant_id': string(createdTenant.id),
      'billing_period': string('12/2026'),
      'amount': {'integerValue': '750000'},
      'payment_method': string('CASH'),
      'transaction_status': string('SUCCESS'),
      'confirmed_by': string(uid),
    });
    if (const bool.fromEnvironment('HYBRID_BILLING_API')) {
      await HybridContractTerminationRepository(
        ContractTerminationApiDataSource(
          auth: auth,
          baseUrl: FirebaseEnvironment.apiBaseUrl,
        ),
      ).terminate(terminationDraft);
    } else {
      await repository.terminateContract(terminationDraft);
    }
    final finalInvoice = await inspect('Invoices/$finalInvoiceId');
    expect(finalInvoice['remaining_amount']['integerValue'], '0');
    final endedContract = await repository.getContract(secondId);
    expect(endedContract?.contractEnded, isTrue);
    expect(endedContract?.moveOutDate, isNotNull);
    expect(endedContract?.depositRefundAmount, 0);
    expect(
      (await firestore.collection('Rooms').doc(secondRoom.id).get())
          .data()!['room_status'],
      'AVAILABLE',
    );
    expect(
      (await firestore.collection('ContractRoomLocks').doc(secondRoom.id).get())
          .data()!['contract_id'],
      isNull,
    );
    final terminationNotice = await inspect(
      'Notifications/${secondId}_CONTRACT_TERMINATED',
    );
    expect(
      terminationNotice['notification_type']['stringValue'],
      'CONTRACT_TERMINATED',
    );
    final replacementId = await repository.createContract(
      draft(secondRoom, reuse: match.id),
    );
    expect((await repository.getContract(secondId))?.contractEnded, isTrue);
    expect(
      (await repository.getContract(replacementId))?.contractEnded,
      isFalse,
    );
    expect(
      (await firestore.collection('ContractRoomLocks').doc(secondRoom.id).get())
          .data()!['contract_id'],
      replacementId,
    );

    // Exercise the complete Owner termination form through the production
    // AppRouter and real Firestore repositories after the released room is
    // occupied by its replacement contract.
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
    final invoiceRepository = FirestoreOwnerInvoiceRepository(
      firestore,
      auth,
      rooms,
    );
    final outstandingForReplacement = (await invoiceRepository.getDirectory())
        .invoices
        .where(
          (invoice) =>
              invoice.contractId == replacementId && invoice.remaining > 0,
        );
    expect(
      outstandingForReplacement,
      isEmpty,
      reason:
          'A fresh replacement contract should have no outstanding invoice.',
    );
    final router = AppRouter(authCubit: authCubit);
    await tester.pumpWidget(
      BlocProvider.value(
        value: authCubit,
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<OwnerContractRepository>.value(
              value: repository,
            ),
            RepositoryProvider<OwnerBillRepository>.value(
              value: invoiceRepository,
            ),
            RepositoryProvider<ContractTerminationApiRepository>.value(
              value: HybridContractTerminationRepository(
                ContractTerminationApiDataSource(
                  auth: auth,
                  baseUrl: FirebaseEnvironment.apiBaseUrl,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            onGenerateRoute: router.onGenerateRoute,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.contractTermination,
                    arguments: replacementId,
                  ),
                  child: const Text('Open termination'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(authCubit.currentUser?.role.name, 'owner');
    final ownerNavigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    ownerNavigator.pushNamed(
      AppRoutes.contractTermination,
      arguments: replacementId,
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var attempt = 0; attempt < 30; attempt++) {
      await tester.pump(const Duration(milliseconds: 300));
      if (find.text('Tiền cọc thực tế đã nhận (đ)').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.text('Thanh lý hợp đồng'), findsOneWidget);
    final terminationState = BlocProvider.of<ContractTerminationCubit>(
      tester.element(find.byType(ContractTerminationPage)),
    ).state;
    expect(
      terminationState,
      isA<ContractTerminationReady>(),
      reason: 'Termination must load cleanly before the UI flow is exercised.',
    );
    expect(
      (terminationState as ContractTerminationReady).outstandingInvoices,
      isEmpty,
      reason: 'Replacement contract must start with no unpaid invoices.',
    );
    Finder field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
    final receivedField = field('Tiền cọc thực tế đã nhận (đ)');
    final deductionField = field('Khoản khấu trừ (đ)');
    final reasonField = field('Lý do thanh lý');
    Future<void> reveal(Finder target) async {
      final list = find.byType(ListView).last;
      for (var attempt = 0; attempt < 10; attempt++) {
        if (target.evaluate().isNotEmpty) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          return;
        }
        await tester.drag(list, const Offset(0, -320));
        await tester.pumpAndSettle();
      }
      expect(
        target,
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((item) => item.data)
            .whereType<String>()
            .join(' | '),
      );
    }

    await reveal(receivedField);
    expect(receivedField, findsOneWidget);
    await tester.enterText(receivedField, '500000');
    await reveal(deductionField);
    await tester.enterText(deductionField, '100000');
    await reveal(reasonField);
    await tester.enterText(reasonField, 'Hai bên thống nhất kết thúc thuê');
    final deductionReason = field('Lý do khấu trừ');
    await reveal(deductionReason);
    await tester.enterText(deductionReason, 'Khấu trừ tiền sửa chữa');
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.textContaining('400.000 đ'), findsOneWidget);
    final refundConfirmation = find.ancestor(
      of: find.text('Tôi xác nhận đã hoàn trả số tiền trên cho người thuê'),
      matching: find.byType(CheckboxListTile),
    );
    await tester.ensureVisible(refundConfirmation);
    await tester.tap(refundConfirmation);
    await tester.pumpAndSettle();
    final noAdditionalInvoice = find.byKey(
      const Key('contractNoFinalInvoiceConfirmation'),
    );
    final list = find.byType(ListView).last;
    // The no-additional-invoice choice is above the deposit section. Scroll
    // back up before asking the lazy ListView to build it.
    for (
      var attempt = 0;
      attempt < 10 && noAdditionalInvoice.evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(list, const Offset(0, 360));
      await tester.pumpAndSettle();
    }
    await reveal(noAdditionalInvoice);
    await tester.tap(noAdditionalInvoice);
    await tester.pumpAndSettle();
    final terminateAction = find.byKey(
      const Key('contractTerminationSubmitButton'),
    );
    await reveal(terminateAction);
    await tester.tap(terminateAction);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      (await repository.getContract(replacementId))?.contractEnded,
      isTrue,
    );
    expect(
      (await firestore.collection('Rooms').doc(secondRoom.id).get())
          .data()?['room_status'],
      'AVAILABLE',
    );
    expect(
      (await inspect(
        'ContractRoomLocks/${secondRoom.id}',
      ))['contract_id']['nullValue'],
      isNull,
    );
    expect(
      (await inspect(
        'Notifications/${replacementId}_CONTRACT_TERMINATED',
      ))['notification_type']['stringValue'],
      'CONTRACT_TERMINATED',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await authCubit.close();
    await auth.signOut();
    await expectLater(
      firestore
          .collection('Contracts')
          .doc(firstId)
          .get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    final otherEmail =
        'other-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: otherEmail,
      password: 'Test-only-password-42!',
    );
    await auth.currentUser!.sendEmailVerification();
    final verifyRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final verifyResponse = await verifyRequest.close();
    final verifyPayload =
        jsonDecode(await utf8.decodeStream(verifyResponse))
            as Map<String, dynamic>;
    final verifyCodes = (verifyPayload['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    await auth.applyActionCode(
      verifyCodes.lastWhere((item) => item['email'] == otherEmail)['oobCode']
          as String,
    );
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final otherUid = auth.currentUser!.uid;
    await seed('Users/$otherUid', {
      'user_id': string(otherUid),
      'firebase_uid': string(otherUid),
      'email': string(otherEmail),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$otherUid', {
      'user_id': string(otherUid),
      'user_document_id': string(otherUid),
    });
    for (final path in [
      'ContractRoomLocks/${firstRoom.id}',
      'Contracts/$firstId',
      'Tenants/${createdTenant.id}',
    ]) {
      await expectLater(
        firestore.doc(path).get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    }
    expect((await rooms.getInventory()).detailFor(firstRoom.id), isNull);
  });
}
