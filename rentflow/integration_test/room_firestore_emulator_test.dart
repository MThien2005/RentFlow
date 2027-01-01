import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/firestore_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/domain/entities/room_utility_billing_config.dart';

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

  testWidgets('Room repository reads and writes only the signed-in owner data', (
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
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final email =
        'room-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: email,
      password: 'Test-only-password-42!',
    );
    await auth.currentUser!.sendEmailVerification();
    final codeRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final codesResponse = await codeRequest.close();
    expect(codesResponse.statusCode, 200);
    final payload =
        jsonDecode(await utf8.decodeStream(codesResponse))
            as Map<String, dynamic>;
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

    Map<String, String> string(String value) => {'stringValue': value};
    Map<String, String> integer(String value) => {'integerValue': value};
    Map<String, String> timestamp(String value) => {'timestampValue': value};
    Map<String, dynamic> doubleValue(double value) => {'doubleValue': value};
    await seed('Users/$uid', {
      'user_id': string(uid),
      'firebase_uid': string(uid),
      'email': string(email),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$uid', {
      'user_id': string(uid),
      'user_document_id': string(uid),
    });
    await seed('Properties/room-test-house', {
      'owner_id': string(uid),
      'property_name': string('Nhà thử'),
      'address': string('Địa chỉ'),
      'property_status': string('ACTIVE'),
    });
    await seed('Properties/room-other-house', {
      'owner_id': string('other'),
      'property_name': string('Nhà khác'),
      'address': string('Địa chỉ'),
      'property_status': string('ACTIVE'),
    });
    final repository = FirestoreRoomRepository(
      FirestoreRoomDataSource(firestore, auth),
    );
    expect((await repository.getInventory()).rooms, isEmpty);
    final created = await repository.addRoom(
      code: 'A101',
      propertyId: 'room-test-house',
      floor: 0,
      areaSqm: 30.5,
      rentVnd: 1000000,
      type: '',
      note: 'Ghi chú',
      utilityBilling: const RoomUtilityBillingConfig(
        electricity: ElectricityBillingMode.fixedPerRoom,
        water: WaterBillingMode.byPerson,
      ),
    );
    expect(created.propertyId, 'room-test-house');
    expect(created.floor, 0);
    expect(created.areaSqm, 30.5);
    final stored = await firestore.collection('Rooms').doc(created.id).get();
    final lock = await firestore
        .collection('ContractRoomLocks')
        .doc(created.id)
        .get();
    expect(lock.data()?['owner_id'], uid);
    expect(lock.data()?['property_id'], 'room-test-house');
    expect(lock.data()?['contract_id'], isNull);
    expect(stored.data()!['floor'], 0);
    expect(stored.data()!.containsKey('room_type'), isFalse);
    expect(stored.data()?['electricity_billing_mode'], 'FIXED_PER_ROOM');
    expect(stored.data()?['water_billing_mode'], 'BY_PERSON');
    await expectLater(
      repository.addRoom(
        code: ' A101 ',
        propertyId: 'room-test-house',
        floor: 0,
        areaSqm: 30,
        rentVnd: 1000000,
        type: '',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await repository.getInventory()).rooms, hasLength(1));
    final services = await firestore
        .collection('Services')
        .where('owner_id', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
    expect(services.docs, isEmpty);
    await repository.updateRoom(
      created.copyWith(
        code: 'A102',
        floor: 2,
        note: 'Đã sửa',
        utilityBilling: const RoomUtilityBillingConfig(
          electricity: ElectricityBillingMode.byKwh,
          water: WaterBillingMode.byM3,
        ),
      ),
    );
    await repository.updateRoomStatus(created, RoomStatus.maintenance);
    final updated = await repository.getRoomDetail(created.id);
    expect(updated!.room.code, 'A102');
    expect(updated.room.floor, 2);
    expect(updated.room.note, 'Đã sửa');
    expect(updated.room.status, RoomStatus.maintenance);
    expect(
      updated.room.utilityBilling.electricity,
      ElectricityBillingMode.byKwh,
    );
    expect(updated.room.utilityBilling.water, WaterBillingMode.byM3);
    await expectLater(
      repository.addRoom(
        code: 'B1',
        propertyId: 'room-other-house',
        floor: 0,
        areaSqm: 20,
        rentVnd: 1,
        type: '',
      ),
      throwsA(anything),
    );
    await auth.signOut();
    await expectLater(repository.getInventory(), throwsStateError);
    await auth.signInWithEmailAndPassword(
      email: email,
      password: 'Test-only-password-42!',
    );
    expect((await repository.getInventory()).rooms.single.id, created.id);

    await seed('Tenants/room-test-tenant', {
      'tenant_id': string('room-test-tenant'),
      'owner_id': string(uid),
      'full_name': string('Tenant thử'),
      'phone_number': string('0900000000'),
      'link_status': string('UNLINKED'),
    });
    await seed('Contracts/room-test-active-contract', {
      'owner_id': string(uid),
      'property_id': string('room-test-house'),
      'room_id': string(created.id),
      'tenant_id': string('room-test-tenant'),
      'contract_status': string('ACTIVE'),
      'monthly_rent': integer('6500000'),
      'start_date': timestamp('2026-12-01T00:00:00.000Z'),
      'end_date': timestamp('2027-12-28T17:00:00.000Z'),
    });
    await seed('ContractRoomLocks/${created.id}', {
      'owner_id': string(uid),
      'property_id': string('room-test-house'),
      'room_id': string(created.id),
      'contract_id': string('room-test-active-contract'),
    });
    await seed('Rooms/${created.id}', {
      'room_number': string('A101'),
      'property_id': string('room-test-house'),
      'room_status': string('OCCUPIED'),
      'base_rent': integer('10000'),
      'area': doubleValue(30.5),
      'floor': integer('0'),
      'room_type': string(''),
      'note': string(''),
    });
    final inventory = await repository.getInventory();
    final occupied = inventory.rooms.single;
    expect(occupied.rentVnd, 10000);
    expect(occupied.activeContractRentVnd, 6500000);
    expect(occupied.displayedRentVnd, 6500000);
    expect(occupied.displayedRentLabel, 'Giá hợp đồng');
  });
}
