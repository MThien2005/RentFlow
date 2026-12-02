import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/room/presentation/pages/room_detail_page.dart';

void main() {
  testWidgets('room detail quick action opens the invoice wizard route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cubit = RoomCubit(
      MockRoomRepository(dataSource: MockRoomDataSource()),
    );
    addTearDown(cubit.close);
    InvoiceCreationRouteArguments? receivedArguments;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: BlocProvider.value(
          value: cubit,
          child: const RoomDetailPage(roomId: 'room-a101'),
        ),
        onGenerateRoute: (settings) {
          if (settings.name != AppRoutes.billCreate) return null;
          receivedArguments =
              settings.arguments! as InvoiceCreationRouteArguments;
          return MaterialPageRoute<bool>(
            settings: settings,
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Wizard hóa đơn'),
                ),
              ),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tạo hóa đơn'));
    await tester.pumpAndSettle();

    expect(find.text('Wizard hóa đơn'), findsOneWidget);
    expect(find.text('Tạo hóa đơn phòng?'), findsNothing);
    expect(receivedArguments?.roomId, 'room-a101');
    expect(receivedArguments?.propertyId, 'property-a');
    expect(tester.takeException(), isNull);
  });
}
