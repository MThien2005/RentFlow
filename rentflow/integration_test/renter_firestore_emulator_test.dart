import 'dart:async';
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
import 'package:rentflow/features/contract/data/repositories/firestore_owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/presentation/pages/owner_contract_detail_page.dart';
import 'package:rentflow/features/renter/data/repositories/firestore_renter_repository.dart';
import 'package:rentflow/features/renter/domain/entities/renter_records.dart';
import 'package:rentflow/features/renter/domain/repositories/renter_repository.dart';
import 'package:rentflow/features/renter/presentation/bloc/renter_detail_cubit.dart';
import 'package:rentflow/features/renter/presentation/pages/renter_detail_page.dart';
import 'package:rentflow/features/renter/presentation/pages/renter_list_page.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/firestore_room_repository.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/room/presentation/pages/room_detail_page.dart';
import 'package:rentflow/features/tenant/link/data/firestore_tenant_link_repository.dart';
import 'package:rentflow/features/tenant/link/domain/tenant_link_repository.dart';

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

  testWidgets('Owner opens and updates the same Firestore renter profile', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators ||
        !const bool.fromEnvironment('RENTER_PROFILE_RULES')) {
      fail('This test requires the renter-profile Rules Emulator.');
    }
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final email =
        'renter-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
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
    final propertyId = 'renter-home-$uid';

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
    await seed('Users/$uid', {
      'user_id': string(uid),
      'firebase_uid': string(uid),
      'email': string(email),
      'full_name': string('Renter Emulator Owner'),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$uid', {
      'user_id': string(uid),
      'user_document_id': string(uid),
    });
    await seed('Properties/$propertyId', {
      'owner_id': string(uid),
      'property_name': string('Nhà người thuê'),
      'address': string('Địa chỉ Emulator'),
      'property_status': string('ACTIVE'),
    });
    expect(auth.currentUser?.emailVerified, isTrue);
    final propertySnapshot = await firestore
        .collection('Properties')
        .doc(propertyId)
        .get(const GetOptions(source: Source.server));
    expect(propertySnapshot.data()?['owner_id'], uid);

    final roomDataSource = FirestoreRoomDataSource(firestore, auth);
    final rooms = FirestoreRoomRepository(roomDataSource);
    final room = await rooms.addRoom(
      code: 'R01',
      propertyId: propertyId,
      floor: 1,
      areaSqm: 25,
      rentVnd: 3000000,
      type: 'Phòng thường',
    );
    final contracts = FirestoreOwnerContractRepository(
      firestore,
      auth,
      roomDataSource,
    );
    final contractId = await contracts.createContract(
      ContractDraft(
        propertyId: propertyId,
        roomId: room.id,
        tenantName: 'Tenant Firestore',
        tenantPhone: '0901234567',
        endDate: DateTime.now().add(const Duration(days: 365)),
        monthlyRent: 3200000,
        depositAmount: 6000000,
        note: '',
      ),
    );
    final contract = (await contracts.getContract(contractId))!;
    final tenantId = contract.representativeTenantId;
    final secondPropertyId = '$propertyId-second';
    await seed('Properties/$secondPropertyId', {
      'owner_id': string(uid),
      'property_name': string('Nhà người thuê thứ hai'),
      'address': string('Địa chỉ Emulator thứ hai'),
      'property_status': string('ACTIVE'),
    });
    final secondRoom = await rooms.addRoom(
      code: 'R02',
      propertyId: secondPropertyId,
      floor: 2,
      areaSqm: 28,
      rentVnd: 3500000,
      type: 'Phòng thường',
    );
    await contracts.createContract(
      ContractDraft(
        propertyId: secondPropertyId,
        roomId: secondRoom.id,
        tenantName: 'Tenant Firestore',
        tenantPhone: '0901234567',
        endDate: DateTime.now().add(const Duration(days: 365)),
        monthlyRent: 3500000,
        depositAmount: 7000000,
        note: '',
        reuseTenantId: tenantId,
      ),
    );
    final renters = FirestoreRenterRepository(firestore, auth, roomDataSource);
    final initial = (await renters.getDetail(tenantId))!;
    expect(initial.profile.id, tenantId);
    expect(initial.profile.birthDate, isNull);
    expect(initial.profile.gender, isNull);
    expect(initial.profile.nationalId, isEmpty);
    expect(initial.profile.hometown, isEmpty);
    expect(initial.profile.contract?.monthlyRentVnd, isIn([3200000, 3500000]));
    expect(
      initial.profile.propertyIds,
      containsAll([propertyId, secondPropertyId]),
    );
    expect(initial.profile.roomCodes, containsAll(['R01', 'R02']));
    final directory = await renters.getDirectory();
    expect(directory.renters, hasLength(1));

    final roomCubit = RoomCubit(rooms);
    await roomCubit.load();
    addTearDown(roomCubit.close);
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
    addTearDown(authCubit.close);
    final linkRepository = FirestoreTenantLinkRepository(firestore, auth);
    await tester.pumpWidget(
      RepositoryProvider<OwnerContractRepository>.value(
        value: contracts,
        child: RepositoryProvider<FirestoreRenterRepository>.value(
          value: renters,
          child: RepositoryProvider<RenterRepository>.value(
            value: renters,
            child: RepositoryProvider<TenantLinkRepository>.value(
              value: linkRepository,
              child: BlocProvider.value(
                value: roomCubit,
                child: MaterialApp(
                  theme: AppTheme.dark,
                  home: RoomDetailPage(roomId: room.id),
                  onGenerateRoute: AppRouter(
                    authCubit: authCubit,
                  ).onGenerateRoute,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Tenant Firestore'), findsOneWidget);
    await tester.ensureVisible(find.text('Tenant Firestore'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Tenant Firestore'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(RenterDetailPage), findsOneWidget);
    expect(find.text('Chưa cập nhật'), findsAtLeastNWidgets(4));

    await tester.tap(find.byTooltip('Chỉnh sửa'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Họ và tên'),
      'Nguyen Van A',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Số điện thoại'),
      '0907654321',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'renter@example.invalid',
    );
    final saveButton = find.widgetWithText(FilledButton, 'Lưu thay đổi');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(saveButton);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nguyen Van A'), findsWidgets);
    expect(find.text('0907654321'), findsOneWidget);
    final draft = RenterDraft(
      fullName: 'Nguyen Van A',
      phone: '0907654321',
      email: 'renter@example.invalid',
      birthDate: DateTime(1994, 4, 3),
      gender: RenterGender.female,
      nationalId: '012345678901',
      hometown: 'Đà Nẵng',
    );
    await renters.updateRenter(tenantId, draft);
    final detailContext = tester.element(find.byType(RenterDetailPage));
    await detailContext.read<RenterDetailCubit>().load(tenantId);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nữ'), findsOneWidget);
    expect(find.text('012345678901'), findsOneWidget);
    expect(find.text('Đà Nẵng'), findsOneWidget);
    expect(find.textContaining('03/04/1994'), findsOneWidget);

    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nguyen Van A'), findsOneWidget);
    await tester.ensureVisible(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Xem chi tiết hợp đồng'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(OwnerContractDetailPage), findsOneWidget);
    expect(find.text('Nguyen Van A'), findsOneWidget);
    expect(find.text('0907654321'), findsOneWidget);
    await tester.tap(find.text('Nguyen Van A').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(RenterDetailPage), findsOneWidget);
    expect(find.text('012345678901'), findsOneWidget);

    Navigator.of(tester.element(find.byType(RenterDetailPage))).pop();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    Navigator.of(tester.element(find.byType(OwnerContractDetailPage))).pop();
    await tester.pumpAndSettle(const Duration(seconds: 1));
    unawaited(
      Navigator.of(
        tester.element(find.byType(RoomDetailPage)),
      ).pushNamed<void>(AppRoutes.tenants),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(RenterListPage), findsOneWidget);
    expect(find.text('Nguyen Van A'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'R02');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nguyen Van A'), findsOneWidget);
    await tester.tap(find.byTooltip('Lọc theo nhà trọ'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Nhà người thuê thứ hai'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Nguyen Van A'), findsOneWidget);
    expect(find.byTooltip('Thêm người thuê'), findsNothing);
    expect(find.byType(RenterListPage), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await auth.signOut();
  });
}
