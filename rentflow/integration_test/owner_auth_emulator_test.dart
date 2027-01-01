import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/repositories/auth_repository.dart';

Future<void> updateEmulatorDocument(
  String collection,
  String document,
  String field,
  Object value,
) async {
  final http = HttpClient();
  try {
    final request = await http.patchUrl(
      Uri.parse(
        'http://127.0.0.1:8089/v1/projects/demo-rentflow/databases/(default)/documents/$collection/$document?updateMask.fieldPaths=$field',
      ),
    );
    request.headers.set('Authorization', 'Bearer owner');
    request.headers.contentType = ContentType.json;
    request.write(
      jsonEncode({
        'fields': {
          field: value is bool
              ? {'booleanValue': value}
              : {'stringValue': value},
        },
      }),
    );
    final response = await request.close();
    expect(response.statusCode, 200);
    await response.drain<void>();
  } finally {
    http.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
  });

  for (final role in [UserRole.owner, UserRole.tenant]) {
    testWidgets(
      '${role.name} completes registration and restores an emulator session',
      (tester) async {
        await updateEmulatorDocument(
          'AuthRegistrationSettings',
          'tenant',
          'enabled',
          true,
        );
        await updateEmulatorDocument(
          'AuthRegistrationSettings',
          'owner',
          'enabled',
          true,
        );
        final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
        await auth.signOut();
        final repository = FirebaseAuthRepository(
          FirebaseAuthDataSource(auth),
          FirestoreAuthDataSource(
            FirebaseFirestore.instanceFor(app: FirebaseEnvironment.app),
          ),
        );
        final email =
            'owner-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
        const password = 'Test-only-password-42!';
        await repository.createAccount(email, password);
        await repository.sendVerification();
        await expectLater(
          repository.completeRegistration(
            role: role,
            fullName: 'Owner Test',
            phoneNumber: '0900000000',
          ),
          throwsA(
            isA<AuthFailure>().having(
              (failure) => failure.reason,
              'reason',
              AuthFailureReason.verificationRequired,
            ),
          ),
        );

        final http = HttpClient();
        try {
          final request = await http.getUrl(
            Uri.parse(
              'http://127.0.0.1:9099/emulator/v1/projects/demo-rentflow/oobCodes',
            ),
          );
          final response = await request.close();
          expect(response.statusCode, 200);
          final json =
              jsonDecode(await utf8.decodeStream(response))
                  as Map<String, dynamic>;
          final codes = (json['oobCodes'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
          final code =
              codes.lastWhere((item) => item['email'] == email)['oobCode']
                  as String;
          await auth.applyActionCode(code);
        } finally {
          http.close();
        }
        await expectLater(
          repository.loadProfile(),
          throwsA(
            isA<AuthFailure>().having(
              (failure) => failure.reason,
              'reason',
              AuthFailureReason.profileMissing,
            ),
          ),
        );
        final owner = await repository.completeRegistration(
          role: role,
          fullName: 'Owner Test',
          phoneNumber: '0900000000',
        );
        expect(owner.role, role);
        final retry = await repository.completeRegistration(
          role: role,
          fullName: 'Owner Test',
          phoneNumber: '0900000000',
        );
        expect(retry.id, owner.id);
        await expectLater(
          repository.completeRegistration(
            role: role,
            fullName: 'Different Owner',
            phoneNumber: '0900000000',
          ),
          throwsA(isA<AuthFailure>()),
        );
        expect((await repository.restoreSession())?.id, owner.id);
        await repository.signOut();
        expect(await repository.restoreSession(), isNull);
        await expectLater(
          repository.createAccount(email, password),
          throwsA(isA<AuthFailure>()),
        );
        await expectLater(
          repository.signIn(
            username: email,
            password: 'incorrect-password',
            role: UserRole.owner,
          ),
          throwsA(isA<AuthFailure>()),
        );
        await repository.sendPasswordReset(email);
        final loggedIn = await repository.signIn(
          username: email,
          password: password,
          role: role,
        );
        expect(loggedIn.role, role);
        await updateEmulatorDocument(
          'Users',
          owner.id,
          'account_status',
          'DISABLED',
        );
        await expectLater(
          repository.loadProfile(),
          throwsA(
            isA<AuthFailure>().having(
              (failure) => failure.reason,
              'reason',
              AuthFailureReason.denied,
            ),
          ),
        );
        await updateEmulatorDocument(
          'Users',
          owner.id,
          'account_status',
          'ACTIVE',
        );
        await updateEmulatorDocument(
          'AuthUidMappings',
          auth.currentUser!.uid,
          'user_document_id',
          'missing',
        );
        await expectLater(
          repository.loadProfile(),
          throwsA(isA<AuthFailure>()),
        );
        await repository.signOut();
      },
    );
  }
}
