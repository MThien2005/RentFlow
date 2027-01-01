import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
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
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/service/data/datasources/firestore_service_data_source.dart';
import 'package:rentflow/features/service/data/repositories/firestore_service_repository.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';
import 'package:rentflow/features/service/domain/usecases/get_service_catalog.dart';
import 'package:rentflow/features/service/domain/usecases/save_service.dart';
import 'package:rentflow/features/service/domain/usecases/set_service_status.dart';
import 'package:rentflow/features/service/domain/usecases/remove_or_archive_service.dart';
import 'package:rentflow/features/service/presentation/bloc/service_cubit.dart';
import 'package:rentflow/features/service/presentation/pages/add_service_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Service routes preserve typed results, cancellation, and completion flow',
    (tester) async {
      if (!FirebaseEnvironment.useEmulators) {
        fail('This test requires FIREBASE_EMULATORS=true.');
      }
      expect(defaultTargetPlatform, TargetPlatform.iOS);
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');

      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final firestore = FirebaseFirestore.instanceFor(
        app: FirebaseEnvironment.app,
      );
      final http = HttpClient();
      final email =
          'service-navigation-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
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
          codes.lastWhere((item) => item['email'] == email)['oobCode']
              as String;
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

      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final propertyId = 'service-navigation-property-$suffix';
      final roomId = 'service-navigation-room-$suffix';
      await seed('Users/$uid', {
        'user_id': string(uid),
        'firebase_uid': string(uid),
        'email': string(email),
        'full_name': string('Service Router Owner'),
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
        'property_name': string('Service Router Property'),
        'address': string('Emulator'),
        'property_status': string('ACTIVE'),
      });
      await seed('Rooms/$roomId', {
        'property_id': string(propertyId),
        'room_number': string('R01'),
        'area': integer(30),
        'base_rent': integer(1000000),
        'room_status': string('AVAILABLE'),
        'note': string(''),
      });

      final roomDataSource = FirestoreRoomDataSource(firestore, auth);
      final repository = FirestoreServiceRepository(
        FirestoreServiceDataSource(firestore, auth, roomDataSource),
      );
      final serviceCubit = ServiceCubit(
        getCatalog: GetServiceCatalog(repository),
        saveService: SaveService(repository),
        setStatus: SetServiceStatus(repository),
        removeService: RemoveOrArchiveService(repository),
      );
      await serviceCubit.load();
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
      expect(authCubit.currentUser?.role, UserRole.owner);
      expect(authCubit.currentUser?.id, uid);
      final router = AppRouter(authCubit: authCubit);
      addTearDown(() async {
        await auth.signOut();
        http.close(force: true);
        await serviceCubit.close();
        await authCubit.close();
      });

      final callerKey = GlobalKey<_ServiceResultCallerState>();
      await tester.pumpWidget(
        _withServiceRouter(
          serviceCubit: serviceCubit,
          authCubit: authCubit,
          child: MaterialApp(
            theme: AppTheme.light,
            onGenerateRoute: router.onGenerateRoute,
            home: _ServiceResultCaller(key: callerKey, roomId: roomId),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tạo dịch vụ trả kết quả'));
      await tester.pumpAndSettle();
      await _enterServiceDetails(tester, 'Typed service result');
      expect(find.text('Phạm vi áp dụng'), findsWidgets);
      await tester.tap(find.text('Tiếp tục').last);
      await tester.pumpAndSettle();

      final returnedService = callerKey.currentState!.returnedService;
      expect(returnedService, isA<ServiceItem>());
      expect(returnedService!.name, 'Typed service result');
      expect(returnedService.id, isNotEmpty);
      expect(returnedService.scopeType, ServiceScopeType.selectedRooms);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Mở rồi hủy dịch vụ'));
      await tester.pumpAndSettle();
      await _enterServiceDetails(tester, 'Cancelled service');
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.text('Thông tin dịch vụ'), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(callerKey.currentState!.hasReturned, isTrue);
      expect(callerKey.currentState!.returnedService, isNull);
      expect(tester.takeException(), isNull);

      final servicesAfterCancel = await firestore
          .collection('Services')
          .where('owner_id', isEqualTo: uid)
          .get(const GetOptions(source: Source.server));
      expect(servicesAfterCancel.docs, hasLength(1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await serviceCubit.load();
      await tester.pumpWidget(
        _withServiceRouter(
          serviceCubit: serviceCubit,
          authCubit: authCubit,
          child: MaterialApp(
            theme: AppTheme.light,
            initialRoute: AppRoutes.services,
            onGenerateRoute: router.onGenerateRoute,
            onGenerateInitialRoutes: (_) => [
              router.onGenerateRoute(
                const RouteSettings(name: AppRoutes.services),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dịch vụ'), findsWidgets);

      await tester.tap(find.byTooltip('Tạo dịch vụ'));
      await tester.pumpAndSettle();
      await _enterServiceDetails(tester, 'Completed service');
      expect(find.text('Phạm vi áp dụng'), findsWidgets);
      await tester.tap(find.text('Service Router Property'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phòng R01'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục').last);
      await tester.pumpAndSettle();

      expect(find.text('Dịch vụ đã sẵn sàng'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Về danh sách dịch vụ'));
      await tester.pumpAndSettle();
      expect(find.text('Completed service'), findsOneWidget);
      expect(find.text('Typed service result'), findsOneWidget);

      final savedServices = await firestore
          .collection('Services')
          .where('owner_id', isEqualTo: uid)
          .get(const GetOptions(source: Source.server));
      expect(savedServices.docs, hasLength(2));
      expect(
        savedServices.docs.map((doc) => doc.data()['service_name']).toSet(),
        {'Typed service result', 'Completed service'},
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _withServiceRouter({
  required ServiceCubit serviceCubit,
  required AuthCubit authCubit,
  required Widget child,
}) => MultiBlocProvider(
  providers: [
    BlocProvider.value(value: serviceCubit),
    BlocProvider.value(value: authCubit),
  ],
  child: child,
);

Future<void> _enterServiceDetails(WidgetTester tester, String name) async {
  final fields = find.byType(TextFormField);
  expect(fields, findsNWidgets(3));
  await tester.enterText(fields.at(0), name);
  await tester.enterText(fields.at(1), '125000');
  final continueButton = find.text('Tiếp tục').last;
  await tester.ensureVisible(continueButton);
  await tester.tap(continueButton);
  await tester.pumpAndSettle();
}

class _ServiceResultCaller extends StatefulWidget {
  const _ServiceResultCaller({required this.roomId, super.key});

  final String roomId;

  @override
  State<_ServiceResultCaller> createState() => _ServiceResultCallerState();
}

class _ServiceResultCallerState extends State<_ServiceResultCaller> {
  ServiceItem? returnedService;
  bool hasReturned = false;

  Future<void> _createService() async {
    setState(() => hasReturned = false);
    final service = await Navigator.of(context).pushNamed<ServiceItem>(
      AppRoutes.serviceAdd,
      arguments: AddServicePageArguments(
        returnServiceToCaller: true,
        initialRoomId: widget.roomId,
        allowedScopes: const [ServiceScopeType.selectedRooms],
      ),
    );
    if (!mounted) return;
    setState(() {
      returnedService = service;
      hasReturned = true;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            onPressed: _createService,
            child: const Text('Tạo dịch vụ trả kết quả'),
          ),
          FilledButton(
            onPressed: _createService,
            child: const Text('Mở rồi hủy dịch vụ'),
          ),
          if (hasReturned) Text(returnedService?.name ?? 'Kết quả null'),
        ],
      ),
    ),
  );
}

const _authEmulatorPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const _firestoreEmulatorPort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);
