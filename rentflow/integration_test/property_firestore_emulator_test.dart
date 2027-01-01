import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/property/data/repositories/firestore_property_repository.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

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

  testWidgets('Property persists across emulator sessions', (tester) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final settings = await http.patchUrl(
      Uri.parse(
        'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/AuthRegistrationSettings/owner',
      ),
    );
    settings.headers.set('Authorization', 'Bearer owner');
    settings.headers.contentType = ContentType.json;
    settings.write(
      jsonEncode({
        'fields': {
          'enabled': {'booleanValue': true},
        },
      }),
    );
    final settingsResponse = await settings.close();
    expect(settingsResponse.statusCode, 200);
    await settingsResponse.drain<void>();

    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    final authRepository = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(firestore),
    );
    final email =
        'property-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    const password = 'Test-only-password-42!';
    await authRepository.createAccount(email, password);
    await authRepository.sendVerification();
    final request = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final response = await request.close();
    expect(response.statusCode, 200);
    final body =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    final codes = (body['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    await auth.applyActionCode(
      codes.lastWhere((item) => item['email'] == email)['oobCode'] as String,
    );
    final owner = await authRepository.completeRegistration(
      role: UserRole.owner,
      fullName: 'Property Test',
      phoneNumber: '',
    );
    final repository = FirestorePropertyRepository(
      FirestoreRoomDataSource(firestore, auth),
    );
    expect((await repository.getPortfolio()).inventory.properties, isEmpty);
    Future<void> seedProperty(
      String id,
      String ownerId, {
      String? imageUrl,
    }) async {
      final seed = await http.patchUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/Properties/$id',
        ),
      );
      seed.headers.set('Authorization', 'Bearer owner');
      seed.headers.contentType = ContentType.json;
      seed.write(
        jsonEncode({
          'fields': {
            'owner_id': {'stringValue': ownerId},
            'property_name': {'stringValue': id},
            'address': {'stringValue': 'Địa chỉ'},
            'property_status': {'stringValue': 'ACTIVE'},
            if (imageUrl != null) 'image_url': {'stringValue': imageUrl},
          },
        }),
      );
      final result = await seed.close();
      expect(result.statusCode, 200);
      await result.drain<void>();
    }

    await seedProperty('legacy-property', auth.currentUser!.uid);
    await seedProperty('sample-other-owner', 'unrelated-owner');
    final legacy =
        (await repository.getPortfolio()).inventory.properties.single;
    expect(legacy.floorCount, isNull);
    expect(legacy.createdAt, isNull);
    expect(legacy.note, isNull);
    expect(legacy.photoAssets, isEmpty);
    await seedProperty(
      'image-property',
      auth.currentUser!.uid,
      imageUrl: 'https://example.invalid/property.jpg',
    );
    final withImage = (await repository.getPropertyDetail(
      'image-property',
    ))!.summary.property;
    expect(withImage.photoAssets, ['https://example.invalid/property.jpg']);
    await repository.updateProperty(withImage.copyWith(name: 'Tên mới'));
    expect(
      (await repository.getPropertyDetail(
        'image-property',
      ))!.summary.property.photoAssets,
      ['https://example.invalid/property.jpg'],
    );
    final property = await repository.addProperty(
      name: 'Nhà kiểm thử',
      address: 'Địa chỉ kiểm thử',
      ownerId: 'untrusted-owner',
      floorCount: 2,
      status: PropertyStatus.active,
    );
    expect(property.ownerId, owner.id);
    expect(
      (await repository.getPortfolio()).inventory.properties.map(
        (item) => item.id,
      ),
      containsAll(['legacy-property', 'image-property', property.id]),
    );
    expect(
      (await repository.getPortfolio()).inventory.properties,
      hasLength(3),
    );
    expect(
      (await repository.getPropertyDetail(property.id))?.summary.property.name,
      'Nhà kiểm thử',
    );
    await repository.updateProperty(property.copyWith(name: 'Nhà đã sửa'));
    await authRepository.signOut();
    await authRepository.signIn(
      username: email,
      password: password,
      role: UserRole.owner,
    );
    final restored = await repository.getPropertyDetail(property.id);
    expect(restored?.summary.property.name, 'Nhà đã sửa');
    expect(restored?.summary.property.floorCount, 2);
    await expectLater(
      repository.updateProperty(property.copyWith(floorCount: 201)),
      throwsA(isA<FirebaseException>()),
    );
    expect(
      (await repository.getPropertyDetail(
        property.id,
      ))?.summary.property.floorCount,
      2,
    );
    await firestore.disableNetwork();
    await expectLater(
      repository.getPortfolio(),
      throwsA(isA<FirebaseException>()),
    );
    await firestore.enableNetwork();
  });
}
