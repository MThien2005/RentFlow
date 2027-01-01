import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/firestore_room_repository.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';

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

  testWidgets(
    'Owner records utility readings in Room detail and invoice catalog reads them',
    (tester) async {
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
      await auth.signOut();

      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final email = 'utility-reading-$suffix@example.invalid';
      const password = 'Utility-reading-emulator-password-42!';
      await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await auth.currentUser!.sendEmailVerification();
      final codeRequest = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final codeResponse = await codeRequest.close();
      expect(codeResponse.statusCode, 200);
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

      final propertyId = 'utility-home-$suffix';
      final roomId = 'utility-room-$suffix';
      final tenantId = 'utility-tenant-$suffix';
      final contractId = 'utility-contract-$suffix';
      Future<void> seed(String path, Map<String, Object?> fields) async {
        final request = await http.patchUrl(
          Uri.parse(
            'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
          ),
        );
        request.headers.set('Authorization', 'Bearer owner');
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({'fields': fields}));
        final response = await request.close();
        expect(
          response.statusCode,
          200,
          reason: await utf8.decodeStream(response),
        );
      }

      Map<String, Object?> string(String value) => {'stringValue': value};
      Map<String, Object?> integer(int value) => {
        'integerValue': value.toString(),
      };
      Map<String, Object?> decimal(double value) => {'doubleValue': value};
      Map<String, Object?> timestamp(DateTime value) => {
        'timestampValue': value.toUtc().toIso8601String(),
      };
      final now = DateTime.now();
      final periodStart = DateTime(now.year, now.month);
      await seed('Users/$uid', {
        'user_id': string(uid),
        'firebase_uid': string(uid),
        'email': string(email),
        'full_name': string('Utility Reading Owner'),
        'phone_number': string(''),
        'role': string('OWNER'),
        'account_status': string('ACTIVE'),
      });
      await seed('AuthUidMappings/$uid', {
        'user_id': string(uid),
        'user_document_id': string(uid),
      });
      await seed('Properties/$propertyId', {
        'owner_id': string(uid),
        'property_name': string('Utility Home'),
        'address': string('Emulator'),
        'property_status': string('ACTIVE'),
        'floor_count': integer(2),
        'contact_info': {
          'mapValue': {'fields': {}},
        },
        'note': string(''),
        'created_at': timestamp(periodStart),
        'updated_at': timestamp(periodStart),
      });
      await seed('Rooms/$roomId', {
        'property_id': string(propertyId),
        'room_number': string('U01'),
        'floor': integer(1),
        'area': decimal(25),
        'base_rent': integer(1000000),
        'room_status': string('OCCUPIED'),
        'note': string(''),
        'created_at': timestamp(periodStart),
        'updated_at': timestamp(periodStart),
      });
      await seed('Tenants/$tenantId', {
        'tenant_id': string(tenantId),
        'owner_id': string(uid),
        'full_name': string('Utility Tenant'),
        'phone_number': string('0901234567'),
        'email': string(''),
        'user_id': {'nullValue': null},
        'link_status': string('UNLINKED'),
      });
      await seed('Contracts/$contractId', {
        'owner_id': string(uid),
        'property_id': string(propertyId),
        'room_id': string(roomId),
        'tenant_id': string(tenantId),
        'representative_tenant_id': string(tenantId),
        'contract_status': string('ACTIVE'),
        'start_date': timestamp(DateTime.utc(2020)),
        'end_date': timestamp(DateTime.utc(2035)),
        'monthly_rent': integer(1000000),
        'deposit_amount': integer(1000000),
      });
      await seed('ContractRoomLocks/$roomId', {
        'owner_id': string(uid),
        'property_id': string(propertyId),
        'room_id': string(roomId),
        'contract_id': string(contractId),
        'updated_at': timestamp(periodStart),
      });
      for (final (type, unit, price) in [
        ('ELECTRICITY', 'kWh', 3500),
        ('WATER', 'm³', 15000),
      ]) {
        await seed('UtilityRates/${roomId}_$type', {
          'property_id': string(propertyId),
          'utility_type': string(type),
          'unit': string(unit),
          'unit_price': integer(price),
          'effective_from': timestamp(DateTime.utc(2020)),
          'effective_to': {'nullValue': null},
          'created_by': string(uid),
        });
      }

      final roomDataSource = FirestoreRoomDataSource(firestore, auth);
      final roomRepository = FirestoreRoomRepository(roomDataSource);
      final roomCubit = RoomCubit(roomRepository);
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
      expect(authCubit.currentUser?.id, uid);
      final router = AppRouter(authCubit: authCubit);
      addTearDown(() async {
        await auth.signOut();
        await roomCubit.close();
        await authCubit.close();
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: authCubit),
            BlocProvider.value(value: roomCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            onGenerateRoute: router.onGenerateRoute,
            home: _RoomRouteCaller(roomId: roomId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở chi tiết phòng'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết phòng'), findsOneWidget);
      await tester.tap(find.text('Ghi chỉ số'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Kỳ ghi nhận: ${now.month.toString().padLeft(2, '0')}/${now.year}',
        ),
        findsOneWidget,
      );
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(5));
      for (final (index, value) in [
        (0, '100'),
        (1, '110'),
        (2, '20'),
        (3, '23'),
      ]) {
        await tester.ensureVisible(fields.at(index));
        await tester.enterText(fields.at(index), value);
      }
      final confirm = find.text('Xác nhận chỉ số');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Đã xác nhận và lưu chỉ số điện nước.'), findsOneWidget);

      final month = now.month.toString().padLeft(2, '0');
      final period = '$month/${now.year}';
      final electricityId = '${roomId}_${now.year}${month}_ELECTRICITY';
      final waterId = '${roomId}_${now.year}${month}_WATER';
      final electricity = await firestore
          .collection('UtilityReadings')
          .doc(electricityId)
          .get(const GetOptions(source: Source.server));
      final water = await firestore
          .collection('UtilityReadings')
          .doc(waterId)
          .get(const GetOptions(source: Source.server));
      expect(electricity.data()?['billing_period'], period);
      expect(electricity.data()?['previous_reading'], 100);
      expect(electricity.data()?['current_reading'], 110);
      expect(electricity.data()?['reading_status'], 'CONFIRMED');
      expect(water.data()?['previous_reading'], 20);
      expect(water.data()?['current_reading'], 23);
      expect(water.data()?['reading_status'], 'CONFIRMED');

      await tester.tap(find.text('Lịch sử'));
      await tester.pumpAndSettle();
      expect(find.text('Kỳ $period'), findsOneWidget);
      expect(
        find.textContaining('100 → 110 kWh · Tiêu thụ 10 kWh'),
        findsOneWidget,
      );
      expect(find.textContaining('20 → 23 m³ · Tiêu thụ 3 m³'), findsOneWidget);

      final catalog = await FirestoreOwnerInvoiceRepository(
        firestore,
        auth,
        roomDataSource,
      ).getCatalog(propertyId: propertyId, periodStart: periodStart);
      final charges = catalog.utilityChargesByRoomId[roomId]!;
      expect(charges, hasLength(2));
      expect(charges.map((charge) => charge.readingId).toSet(), {
        electricityId,
        waterId,
      });
      expect(charges.map((charge) => charge.quantity).toSet(), {10, 3});

      // Adjusting the previous reading creates an immutable audit document.
      // The app does not need read access to a not-yet-created adjustment
      // document: Rules validate the adjustment atomically with its reading.
      final adjustedPeriod = DateTime.utc(now.year, now.month + 1);
      await roomDataSource.addUtilityReading(
        roomId: roomId,
        periodStart: adjustedPeriod,
        electricityKwh: 120,
        waterM3: 25,
        initialElectricityPreviousReading: 105,
        initialWaterPreviousReading: 22,
        recordElectricity: true,
        recordWater: true,
        note: 'Điều chỉnh số bàn giao theo biên bản.',
      );
      final adjustedElectricityId =
          '${roomId}_${adjustedPeriod.year}${adjustedPeriod.month.toString().padLeft(2, '0')}_ELECTRICITY';
      final adjustment = await firestore
          .collection('UtilityReadingAdjustments')
          .doc(adjustedElectricityId)
          .get(const GetOptions(source: Source.server));
      expect(adjustment.exists, isTrue);
      expect(adjustment.data()?['original_previous_reading'], 110);
      expect(adjustment.data()?['adjusted_previous_reading'], 105);
      expect(adjustment.data()?['current_reading'], 120);
      expect(tester.takeException(), isNull);
    },
  );
}

class _RoomRouteCaller extends StatelessWidget {
  const _RoomRouteCaller({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => Navigator.of(
          context,
        ).pushNamed(AppRoutes.roomDetails, arguments: roomId),
        child: const Text('Mở chi tiết phòng'),
      ),
    ),
  );
}
