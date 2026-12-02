import '../../../room/domain/entities/room_records.dart';
import '../../../service/domain/entities/service_records.dart';

class InvoiceCreationCatalog {
  const InvoiceCreationCatalog({required this.rooms, required this.services});

  final List<RoomDetail> rooms;
  final List<ServiceItem> services;
}

class InvoiceCreationRequest {
  const InvoiceCreationRequest({
    required this.roomId,
    required this.billingPeriod,
    required this.dueDate,
    required this.serviceQuantities,
  });

  final String roomId;
  final String billingPeriod;
  final DateTime dueDate;
  final Map<String, int> serviceQuantities;
}

class InvoiceCreationRouteArguments {
  const InvoiceCreationRouteArguments({
    required this.propertyId,
    required this.roomId,
  });

  final String propertyId;
  final String roomId;
}
