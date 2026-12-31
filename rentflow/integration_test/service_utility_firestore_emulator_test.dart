import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/service/data/datasources/firestore_service_data_source.dart';
import 'package:rentflow/features/service/data/repositories/firestore_service_repository.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';
import 'package:rentflow/features/utility/data/datasources/firestore_utility_rate_data_source.dart';
import 'package:rentflow/features/utility/data/repositories/firestore_utility_rate_repository.dart';
import 'package:rentflow/features/utility/domain/entities/utility_rate.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Service and UtilityRates persist through Firestore transactions', (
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
        'service-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    await auth.createUserWithEmailAndPassword(
      email: email,
      password: 'Test-only-password-42!',
    );
    await auth.currentUser!.sendEmailVerification();
    final verificationRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$_authEmulatorPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final verificationResponse = await verificationRequest.close();
    expect(verificationResponse.statusCode, 200);
    final verificationPayload =
        jsonDecode(await utf8.decodeStream(verificationResponse))
            as Map<String, dynamic>;
    final codes = (verificationPayload['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final verificationCode =
        codes.lastWhere((item) => item['email'] == email)['oobCode'] as String;
    await auth.applyActionCode(verificationCode);
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final uid = auth.currentUser!.uid;

    Future<void> seed(String path, Map<String, dynamic> fields) async {
      final request = await http.patchUrl(
        Uri.parse(
          'http://127.0.0.1:$_firestoreEmulatorPort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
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
    Map<String, String> integer(int value) => {'integerValue': '$value'};
    Map<String, String> decimal(double value) => {'doubleValue': '$value'};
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
    await seed('Properties/service-home', {
      'owner_id': string(uid),
      'property_name': string('Service test property'),
      'address': string('Emulator'),
      'property_status': string('ACTIVE'),
    });

    Future<void> seedRoom(String id, String roomNumber) => seed('Rooms/$id', {
      'property_id': string('service-home'),
      'room_number': string(roomNumber),
      'area': decimal(30),
      'base_rent': integer(1000000),
      'room_status': string('AVAILABLE'),
      'note': string(''),
    });

    await seedRoom('service-room-one', 'A01');
    final rooms = FirestoreRoomDataSource(firestore, auth);
    final serviceRepository = FirestoreServiceRepository(
      FirestoreServiceDataSource(firestore, auth, rooms),
    );
    final emptyCatalog = await serviceRepository.getCatalog();
    expect(emptyCatalog.services, isEmpty);
    expect(emptyCatalog.properties.single.rooms, hasLength(1));

    final created = await serviceRepository.saveService(
      const ServiceItem(
        id: '',
        name: 'Internet',
        billingType: ServiceBillingType.fixedPerRoom,
        priceVnd: 100000,
        unit: 'tháng',
        description: 'Phí internet',
        status: ServiceStatus.active,
        scopeType: ServiceScopeType.entireSystem,
        propertyIds: [],
        roomIds: [],
        invoicesCalculated: null,
      ),
    );
    expect(created.id, isNotEmpty);
    expect(created.invoicesCalculated, isNull);
    final serviceDoc = await firestore
        .collection('Services')
        .doc(created.id)
        .get(const GetOptions(source: Source.server));
    expect(serviceDoc.data()!['owner_id'], uid);

    var applications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: created.id)
        .get(const GetOptions(source: Source.server));
    expect(applications.docs, hasLength(1));
    expect(applications.docs.single.data()['price'], 100000);
    expect(applications.docs.single.data()['effective_to'], isNull);

    await seedRoom('service-room-two', 'A02');
    final catalog = await serviceRepository.getCatalog();
    expect(catalog.properties.single.rooms, hasLength(2));
    applications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: created.id)
        .get(const GetOptions(source: Source.server));
    expect(
      applications.docs.where((doc) => doc.data()['effective_to'] == null),
      hasLength(2),
    );

    final service = await serviceRepository.getService(created.id);
    await serviceRepository.saveService(service!.copyWith(priceVnd: 120000));
    applications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: created.id)
        .get(const GetOptions(source: Source.server));
    expect(applications.docs, hasLength(4));
    expect(
      applications.docs.where(
        (doc) =>
            doc.data()['price'] == 100000 && doc.data()['effective_to'] != null,
      ),
      hasLength(2),
    );
    expect(
      applications.docs.where(
        (doc) =>
            doc.data()['price'] == 120000 && doc.data()['effective_to'] == null,
      ),
      hasLength(2),
    );

    await serviceRepository.setStatus(created.id, ServiceStatus.paused);
    applications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: created.id)
        .get(const GetOptions(source: Source.server));
    expect(
      applications.docs.where((doc) => doc.data()['effective_to'] == null),
      isEmpty,
    );
    await serviceRepository.setStatus(created.id, ServiceStatus.active);
    applications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: created.id)
        .get(const GetOptions(source: Source.server));
    expect(applications.docs, hasLength(6));
    expect(
      applications.docs.where((doc) => doc.data()['effective_to'] == null),
      hasLength(2),
    );

    await seedRoom('service-room-three', 'A03');
    final selectedRoomsService = await serviceRepository.saveService(
      const ServiceItem(
        id: '',
        name: 'Cleaning for selected rooms',
        billingType: ServiceBillingType.fixedPerRoom,
        priceVnd: 50000,
        unit: 'tháng',
        description: '',
        status: ServiceStatus.active,
        scopeType: ServiceScopeType.selectedRooms,
        propertyIds: [],
        roomIds: ['service-room-one', 'service-room-two', 'service-room-three'],
        invoicesCalculated: null,
      ),
    );
    final selectedRoomApplications = await firestore
        .collection('AppliedServices')
        .where('service_id', isEqualTo: selectedRoomsService.id)
        .get(const GetOptions(source: Source.server));
    expect(selectedRoomApplications.docs, hasLength(3));
    expect(
      selectedRoomApplications.docs.map((doc) => doc.data()['room_id']).toSet(),
      {'service-room-one', 'service-room-two', 'service-room-three'},
    );

    final rateRepository = FirestoreUtilityRateRepository(
      FirestoreUtilityRateDataSource(firestore, auth, rooms),
    );
    await rateRepository.setRate(
      propertyId: 'service-home',
      type: UtilityType.electricity,
      unitPrice: 3500,
    );
    await rateRepository.setRate(
      propertyId: 'service-home',
      type: UtilityType.electricity,
      unitPrice: 4000,
    );
    final rates = await rateRepository.getRates('service-home');
    expect(rates, hasLength(2));
    expect(rates.where((rate) => rate.isCurrent).single.unitPrice, 4000);
    expect(rates.where((rate) => !rate.isCurrent).single.unitPrice, 3500);
    final lock = await firestore
        .collection('Properties')
        .doc('service-home')
        .collection('UtilityRateLocks')
        .doc('ELECTRICITY')
        .get(const GetOptions(source: Source.server));
    expect(
      lock.data()!['current_rate_id'],
      rates.singleWhere((rate) => rate.isCurrent).id,
    );
  });
}

const _authEmulatorPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const _firestoreEmulatorPort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);
