import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/domain/entities/property_portfolio.dart';
import 'package:rentflow/features/property/presentation/bloc/property_cubit.dart';
import 'package:rentflow/features/property/presentation/pages/property_management_page.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

class _EmptyRepository extends MockPropertyRepository {
  _EmptyRepository() : super(dataSource: MockRoomDataSource());
  bool failLoad = false;

  @override
  Future<PropertyPortfolio> getPortfolio() async {
    if (failLoad) throw StateError('Mất kết nối');
    return const PropertyPortfolio(
      RoomInventory(
        properties: [],
        rooms: [],
        tenants: [],
        contracts: [],
        invoices: [],
        utilityReadings: [],
        repairRequests: [],
        businessDataAvailable: false,
      ),
    );
  }

  @override
  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) async => throw StateError('Ghi thất bại');
}

void main() {
  testWidgets('empty is actionable and write errors are not success', (
    tester,
  ) async {
    final repository = _EmptyRepository();
    final property = PropertyCubit(repository);
    final mockAuth = MockAuthRepository();
    final auth = AuthCubit(
      signIn: SignInWithCredentials(mockAuth),
      signOut: SignOut(mockAuth),
    );
    addTearDown(property.close);
    addTearDown(auth.close);
    await tester.runAsync(
      () => auth.signIn('admin123', 'admin123', UserRole.owner),
    );
    await property.load();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: property),
          BlocProvider.value(value: auth),
        ],
        child: const MaterialApp(home: PropertyManagementPage()),
      ),
    );
    expect(
      find.text(
        'Bạn chưa có nhà trọ nào. Hãy thêm nhà trọ đầu tiên để bắt đầu quản lý.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Thêm nhà trọ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Nhà kiểm thử');
    await tester.enterText(find.byType(TextFormField).at(1), 'Địa chỉ');
    await tester.tap(find.text('Thêm nhà trọ').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ghi thất bại'), findsOneWidget);
    expect(find.text('Đã thêm Nhà kiểm thử.'), findsNothing);
    repository.failLoad = true;
    await property.load();
    await tester.pumpAndSettle();
    expect(find.textContaining('Mất kết nối'), findsOneWidget);
    expect(find.textContaining('Bạn chưa có nhà trọ nào'), findsNothing);
  });
}
