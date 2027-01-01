import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/assignment/data/repositories/mock_manager_assignment_repository.dart';
import 'package:rentflow/features/assignment/domain/entities/manager_assignment.dart';
import 'package:rentflow/features/bill/data/repositories/mock_invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/manager/bill/data/manager_invoice_creation_repository.dart';
import 'package:rentflow/features/manager/dashboard/domain/entities/manager_access.dart';
import 'package:rentflow/features/manager/dashboard/domain/usecases/resolve_manager_access.dart';
import 'package:rentflow/features/manager/service/data/manager_scoped_service_repository.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/mock_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/service/data/datasources/mock_service_data_source.dart';
import 'package:rentflow/features/service/data/repositories/mock_service_repository.dart';
import 'package:rentflow/features/service/domain/entities/service_records.dart';

void main() {
  late MockRoomRepository rooms;
  late MockServiceDataSource serviceData;
  late MockServiceRepository services;
  late MockInvoiceCreationRepository invoices;

  setUp(() {
    rooms = MockRoomRepository(dataSource: MockRoomDataSource());
    serviceData = MockServiceDataSource();
    services = MockServiceRepository(
      roomRepository: rooms,
      dataSource: serviceData,
    );
    invoices = MockInvoiceCreationRepository(
      roomRepository: rooms,
      serviceRepository: services,
    );
  });

  test('only explicitly selected services become invoice charge lines', () async {
    final inventory = await rooms.getInventory();
    final room = inventory.rooms.singleWhere((item) => item.code == 'A101');
    final catalog = await invoices.getCatalog(propertyId: room.propertyId);
    final firstPeriod = DateTime.now().add(const Duration(days: 45));
    final secondPeriod = DateTime(firstPeriod.year, firstPeriod.month + 1);

    expect(catalog.rooms.any((detail) => detail.room.id == room.id), isTrue);
    expect(
      catalog.services.map((service) => service.id),
      contains('service-electricity'),
    );

    final rentOnly = await invoices.createInvoice(
      InvoiceCreationRequest(
        roomId: room.id,
        billingPeriod:
            '${firstPeriod.month.toString().padLeft(2, '0')}/${firstPeriod.year}',
        dueDate: DateTime(firstPeriod.year, firstPeriod.month + 1, 5),
        serviceQuantities: const {},
        rentCalculationMethod: RentCalculationMethod.fullMonth,
      ),
    );
    expect(rentOnly.charges, hasLength(1));
    expect(rentOnly.charges.single.type, InvoiceChargeType.rent);
    expect(rentOnly.amountVnd, room.rentVnd);

    final withElectricity = await invoices.createInvoice(
      InvoiceCreationRequest(
        roomId: room.id,
        billingPeriod:
            '${secondPeriod.month.toString().padLeft(2, '0')}/${secondPeriod.year}',
        dueDate: DateTime(secondPeriod.year, secondPeriod.month + 1, 5),
        serviceQuantities: const {'service-electricity': 12},
        rentCalculationMethod: RentCalculationMethod.fullMonth,
      ),
    );
    expect(withElectricity.charges, hasLength(2));
    expect(withElectricity.charges.last.type, InvoiceChargeType.electricity);
    expect(withElectricity.charges.last.quantity, 12);
    expect(withElectricity.charges.last.unitPrice, 3500);
    expect(withElectricity.charges.last.amount, 42000);
    expect(withElectricity.charges.last.serviceId, 'service-electricity');
    expect(withElectricity.amountVnd, room.rentVnd + 42000);
  });

  test(
    'a room cannot receive two invoices for the same billing period',
    () async {
      final inventory = await rooms.getInventory();
      final room = inventory.rooms.singleWhere((item) => item.code == 'A101');
      final period = DateTime.now().add(const Duration(days: 45));
      final request = InvoiceCreationRequest(
        roomId: room.id,
        billingPeriod:
            '${period.month.toString().padLeft(2, '0')}/${period.year}',
        dueDate: DateTime(period.year, period.month + 1, 5),
        serviceQuantities: const {},
        rentCalculationMethod: RentCalculationMethod.fullMonth,
      );

      await invoices.createInvoice(request);
      await expectLater(invoices.createInvoice(request), throwsStateError);
      final detail = await rooms.getRoomDetail(room.id);
      expect(
        detail!.invoices.where(
          (invoice) => invoice.billingPeriod == request.billingPeriod,
        ),
        hasLength(1),
      );
    },
  );

  test(
    'manager invoice creation requires bills permission and assigned room',
    () async {
      final assignments = MockManagerAssignmentRepository(
        roomRepository: rooms,
      );
      final resolved =
          await ResolveManagerAccess(assignments)('manager-1')
              as ManagerAccessGranted;
      final access = resolved.access;
      final managerServices = ManagerScopedServiceRepository(services, access);
      final managerInvoices = ManagerInvoiceCreationRepository(
        inner: MockInvoiceCreationRepository(
          roomRepository: rooms,
          serviceRepository: managerServices,
        ),
        access: access,
      );

      final catalog = await managerInvoices.getCatalog(
        propertyId: access.propertyId,
      );
      expect(
        catalog.rooms.every(
          (room) => room.room.propertyId == access.propertyId,
        ),
        isTrue,
      );
      await expectLater(
        managerInvoices.getCatalog(propertyId: 'property-b'),
        throwsStateError,
      );

      final otherPropertyRoom = (await rooms.getInventory()).rooms.firstWhere(
        (room) => room.propertyId != access.propertyId,
      );
      await expectLater(
        managerInvoices.createInvoice(
          InvoiceCreationRequest(
            roomId: otherPropertyRoom.id,
            billingPeriod: '01/2099',
            dueDate: DateTime(2099, 2, 5),
            serviceQuantities: const {},
          ),
        ),
        throwsStateError,
      );

      final noBillAccess =
          await ResolveManagerAccess(assignments)('manager-2')
              as ManagerAccessGranted;
      final restricted = ManagerInvoiceCreationRepository(
        inner: invoices,
        access: noBillAccess.access,
      );
      await expectLater(
        restricted.getCatalog(propertyId: noBillAccess.access.propertyId),
        throwsA(isA<ManagerException>()),
      );
    },
  );

  test('service names are rejected case-insensitively when duplicated', () {
    expect(
      () => serviceData.saveService(
        const ServiceItem(
          id: '',
          name: ' internet ',
          billingType: ServiceBillingType.fixedPerRoom,
          priceVnd: 90000,
          unit: 'tháng',
          description: '',
          status: ServiceStatus.active,
          scopeType: ServiceScopeType.selectedRooms,
          propertyIds: [],
          roomIds: ['room-a101'],
          invoicesCalculated: 0,
        ),
      ),
      throwsStateError,
    );
  });
}
