import '../../domain/entities/room_records.dart';

sealed class RoomState {
  const RoomState();
}

final class RoomLoading extends RoomState {
  const RoomLoading();
}

final class RoomLoaded extends RoomState {
  const RoomLoaded({
    required this.inventory,
    this.searchQuery = '',
    this.propertyFilter,
    this.statusFilter,
  });

  final RoomInventory inventory;
  final String searchQuery;
  final String? propertyFilter;
  final RoomStatus? statusFilter;

  List<RoomRecord> get visibleRooms => inventory.rooms.where((room) {
    final query = searchQuery.trim().toLowerCase();
    final tenantNames = inventory.tenants
        .where((item) => item.id == room.tenantId)
        .map((item) => item.fullName)
        .toList();
    final tenant = tenantNames.isEmpty ? null : tenantNames.first;
    return !room.archived &&
        (query.isEmpty ||
            room.code.toLowerCase().contains(query) ||
            (tenant?.toLowerCase().contains(query) ?? false)) &&
        (propertyFilter == null || room.propertyId == propertyFilter) &&
        (statusFilter == null || room.status == statusFilter);
  }).toList();

  List<RoomRecord> get roomsInSelectedProperty => inventory.rooms
      .where(
        (room) =>
            !room.archived &&
            (propertyFilter == null || room.propertyId == propertyFilter),
      )
      .toList();

  bool get hasFilters =>
      propertyFilter != null || statusFilter != null || searchQuery.isNotEmpty;

  RoomLoaded copyWith({
    RoomInventory? inventory,
    String? searchQuery,
    String? propertyFilter,
    bool clearPropertyFilter = false,
    RoomStatus? statusFilter,
    bool clearStatusFilter = false,
  }) {
    return RoomLoaded(
      inventory: inventory ?? this.inventory,
      searchQuery: searchQuery ?? this.searchQuery,
      propertyFilter: clearPropertyFilter
          ? null
          : propertyFilter ?? this.propertyFilter,
      statusFilter: clearStatusFilter
          ? null
          : statusFilter ?? this.statusFilter,
    );
  }
}

final class RoomFailure extends RoomState {
  const RoomFailure(this.message);

  final String message;
}
