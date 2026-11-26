class RoomListRouteArguments {
  const RoomListRouteArguments({this.propertyId, this.vacantOnly = false});

  final String? propertyId;
  final bool vacantOnly;
}

class RoomDetailRouteArguments {
  const RoomDetailRouteArguments({
    required this.roomId,
    this.openCreateTenancy = false,
    this.initialTab = 0,
  });

  final String roomId;
  final bool openCreateTenancy;
  final int initialTab;
}

class RoomFormRouteArguments {
  const RoomFormRouteArguments({required this.roomId});

  final String roomId;
}

class RenterFormRouteArguments {
  const RenterFormRouteArguments({this.renterId});

  final String? renterId;
}
