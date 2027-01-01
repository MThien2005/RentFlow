import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../../service/domain/entities/service_records.dart';
import '../../../service/domain/repositories/service_repository.dart';
import '../../domain/entities/invoice_creation.dart';
import '../../domain/services/invoice_rent_calculator.dart';
import '../../domain/repositories/invoice_creation_repository.dart';

class MockInvoiceCreationRepository implements InvoiceCreationRepository {
  const MockInvoiceCreationRepository({
    required RoomRepository roomRepository,
    required ServiceRepository serviceRepository,
  }) : _roomRepository = roomRepository,
       _serviceRepository = serviceRepository;

  final RoomRepository _roomRepository;
  final ServiceRepository _serviceRepository;
  static const _rentCalculator = InvoiceRentCalculator();

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) async {
    throw StateError('Ghi chỉ số điện nước cần Firestore thật.');
  }

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) async {
    final inventory = await _roomRepository.getInventory();
    final rooms = [
      for (final room in inventory.rooms)
        if (room.propertyId == propertyId && room.status == RoomStatus.occupied)
          if (inventory.detailFor(room.id) case final detail?
              when detail.contract != null && detail.tenant != null)
            detail,
    ];
    final serviceCatalog = await _serviceRepository.getCatalog();
    final services = serviceCatalog.services.where((service) {
      if (service.status != ServiceStatus.active) return false;
      return rooms.any((detail) => _appliesToRoom(service, detail.room));
    }).toList();

    return InvoiceCreationCatalog(
      rooms: rooms,
      services: services,
      rentVndByRoomId: {
        for (final detail in rooms)
          detail.room.id:
              detail.contract?.monthlyRentVnd ?? detail.room.rentVnd,
      },
      servicePricesByRoomId: {
        for (final detail in rooms)
          detail.room.id: {
            for (final service in services)
              if (_appliesToRoom(service, detail.room))
                service.id: InvoiceServicePrice(
                  appliedServiceId: 'mock-${service.id}-${detail.room.id}',
                  unitPrice: service.priceVnd,
                ),
          },
      },
    );
  }

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async {
    final detail = await _roomRepository.getRoomDetail(request.roomId);
    if (detail == null) throw StateError('Không tìm thấy phòng.');
    if (detail.contract == null || detail.tenant == null) {
      throw StateError('Phòng chưa có hợp đồng để tạo hóa đơn.');
    }

    final catalog = await _serviceRepository.getCatalog();
    final services = {
      for (final service in catalog.services) service.id: service,
    };
    final periodParts = request.billingPeriod.split('/');
    final rent = _rentCalculator.calculate(
      monthlyRent: detail.contract!.monthlyRentVnd ?? detail.room.rentVnd,
      contractStart: detail.contract!.startDate,
      contractEnd: detail.contract!.endDate,
      period: DateTime(int.parse(periodParts[1]), int.parse(periodParts[0])),
      method: request.rentCalculationMethod,
    );
    final charges = <InvoiceChargeRecord>[
      InvoiceChargeRecord(
        type: InvoiceChargeType.rent,
        description:
            request.rentCalculationMethod == RentCalculationMethod.fullMonth
            ? 'Tiền thuê phòng · Tính trọn tháng · ${rent.monthlyRent}/tháng'
            : 'Tiền thuê phòng · Theo ngày thực tế · ${rent.daysCharged}/${rent.daysInPeriod} ngày · ${rent.monthlyRent} × ${rent.daysCharged} ÷ ${rent.daysInPeriod}',
        quantity: 1,
        unitPrice: rent.amount,
        amount: rent.amount,
      ),
    ];

    for (final entry in request.serviceQuantities.entries) {
      final service = services[entry.key];
      if (service == null ||
          service.status != ServiceStatus.active ||
          !_appliesToRoom(service, detail.room)) {
        throw StateError('Dịch vụ đã chọn không được áp dụng cho phòng này.');
      }
      if (entry.value < 0 ||
          (service.billingType == ServiceBillingType.fixedPerRoom &&
              entry.value != 1)) {
        throw StateError('Số lượng dịch vụ không hợp lệ.');
      }
      final type = switch (service.unit.toLowerCase()) {
        'kwh' => InvoiceChargeType.electricity,
        'm³' || 'm3' => InvoiceChargeType.water,
        _ => InvoiceChargeType.service,
      };
      final amount = service.priceVnd * entry.value;
      charges.add(
        InvoiceChargeRecord(
          type: type,
          description: service.billingType == ServiceBillingType.fixedPerRoom
              ? service.name
              : '${service.name} (${entry.value} ${service.unit})',
          quantity: entry.value,
          unitPrice: service.priceVnd,
          amount: amount,
          serviceId: service.id,
        ),
      );
    }

    return _roomRepository.createInvoice(
      request.roomId,
      billingPeriod: request.billingPeriod,
      dueDate: request.dueDate,
      charges: charges,
    );
  }

  bool _appliesToRoom(ServiceItem service, RoomRecord room) =>
      switch (service.scopeType) {
        ServiceScopeType.entireSystem => true,
        ServiceScopeType.selectedProperties => service.propertyIds.contains(
          room.propertyId,
        ),
        ServiceScopeType.selectedRooms => service.roomIds.contains(room.id),
      };
}
