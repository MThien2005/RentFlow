import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/room_records.dart';
import '../../domain/repositories/room_repository.dart';
import 'room_state.dart';

class RoomCubit extends Cubit<RoomState> {
  RoomCubit(this._repository) : super(const RoomLoading());

  final RoomRepository _repository;

  Future<void> load() async {
    try {
      final inventory = await _repository.getInventory();
      final previous = state;
      emit(
        previous is RoomLoaded
            ? previous.copyWith(inventory: inventory)
            : RoomLoaded(inventory: inventory),
      );
    } catch (error) {
      emit(RoomFailure('Không thể tải danh sách phòng: $error'));
    }
  }

  void search(String value) {
    final current = state;
    if (current is RoomLoaded) {
      emit(current.copyWith(searchQuery: value));
    }
  }

  void filterByProperty(String? propertyId) {
    final current = state;
    if (current is RoomLoaded) {
      emit(
        propertyId == null
            ? current.copyWith(clearPropertyFilter: true)
            : current.copyWith(propertyFilter: propertyId),
      );
    }
  }

  void filterByStatus(RoomStatus? status) {
    final current = state;
    if (current is RoomLoaded) {
      emit(
        status == null
            ? current.copyWith(clearStatusFilter: true)
            : current.copyWith(statusFilter: status),
      );
    }
  }

  void clearFilters() {
    final current = state;
    if (current is RoomLoaded) {
      emit(
        current.copyWith(
          searchQuery: '',
          clearPropertyFilter: true,
          clearStatusFilter: true,
        ),
      );
    }
  }

  Future<RoomDetail?> getRoomDetail(String roomId) =>
      _repository.getRoomDetail(roomId);

  Future<RoomRecord> addRoom({
    required String code,
    required String propertyId,
    required int floor,
    required double areaSqm,
    required int rentVnd,
    required String type,
  }) async {
    final room = await _repository.addRoom(
      code: code,
      propertyId: propertyId,
      floor: floor,
      areaSqm: areaSqm,
      rentVnd: rentVnd,
      type: type,
    );
    await _refresh();
    return room;
  }

  Future<void> updateRoom(RoomRecord room) async {
    await _repository.updateRoom(room);
    await _refresh();
  }

  Future<ContractRecord> createTenancy({
    required String roomId,
    required String fullName,
    required String phone,
    required int depositVnd,
  }) async {
    final contract = await _repository.createTenancy(
      roomId: roomId,
      fullName: fullName,
      phone: phone,
      depositVnd: depositVnd,
    );
    await _refresh();
    return contract;
  }

  Future<UtilityReadingRecord> addUtilityReading({
    required String roomId,
    required int electricityKwh,
    required int waterM3,
    required String note,
  }) async {
    final reading = await _repository.addUtilityReading(
      roomId: roomId,
      electricityKwh: electricityKwh,
      waterM3: waterM3,
      note: note,
    );
    await _refresh();
    return reading;
  }

  Future<InvoiceRecord> createInvoice(String roomId) async {
    final invoice = await _repository.createInvoice(roomId);
    await _refresh();
    return invoice;
  }

  Future<RepairRequestRecord> createRepairRequest({
    required String roomId,
    required String title,
  }) async {
    final request = await _repository.createRepairRequest(
      roomId: roomId,
      title: title,
    );
    await _refresh();
    return request;
  }

  Future<void> _refresh() async {
    final inventory = await _repository.getInventory();
    final current = state;
    if (current is RoomLoaded) {
      emit(current.copyWith(inventory: inventory));
    } else {
      emit(RoomLoaded(inventory: inventory));
    }
  }
}
