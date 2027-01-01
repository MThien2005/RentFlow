import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/room_records.dart';
import '../../domain/entities/room_utility_billing_config.dart';
import '../../domain/repositories/room_repository.dart';
import '../../domain/usecases/save_room_utility_billing_config.dart';
import 'room_state.dart';

class RoomCreatedRefreshFailure implements Exception {
  const RoomCreatedRefreshFailure(this.cause);

  final Object cause;

  @override
  String toString() =>
      'Đã tạo phòng nhưng không thể tải lại danh sách: $cause. '
      'Vui lòng tải lại, không tạo lại phòng.';
}

class RoomCubit extends Cubit<RoomState> {
  RoomCubit(this._repository) : super(const RoomLoading());

  final RoomRepository _repository;
  late final SaveRoomUtilityBillingConfig _saveRoomBillingConfig =
      SaveRoomUtilityBillingConfig(_repository);
  int _generation = 0;

  void reset() {
    _generation++;
    emit(const RoomLoading());
  }

  Future<void> load() async {
    final generation = ++_generation;
    final previous = state;
    emit(const RoomLoading());
    try {
      final inventory = await _repository.getInventory();
      if (isClosed || generation != _generation) return;
      emit(
        previous is RoomLoaded
            ? previous.copyWith(inventory: inventory)
            : RoomLoaded(inventory: inventory),
      );
    } catch (error) {
      if (isClosed || generation != _generation) return;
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
    RoomStatus status = RoomStatus.vacant,
    String note = '',
    RoomUtilityBillingConfig utilityBilling = const RoomUtilityBillingConfig(),
  }) async {
    final generation = _generation;
    final room = await _repository.addRoom(
      code: code,
      propertyId: propertyId,
      floor: floor,
      areaSqm: areaSqm,
      rentVnd: rentVnd,
      type: type,
      status: status,
      note: note,
      utilityBilling: utilityBilling,
    );
    try {
      await _refresh(generation);
    } catch (error) {
      throw RoomCreatedRefreshFailure(error);
    }
    return room;
  }

  Future<void> updateRoom(RoomRecord room) async {
    final generation = _generation;
    await _saveRoomBillingConfig(room: room, config: room.utilityBilling);
    await _refresh(generation);
  }

  Future<void> updateRoomStatus(RoomRecord room, RoomStatus status) async {
    final generation = _generation;
    await _repository.updateRoomStatus(room, status);
    await _refresh(generation);
  }

  Future<RoomRemovalAction> removeRoom(
    String roomId, {
    required bool archive,
  }) async {
    final generation = _generation;
    final result = await _repository.removeRoom(roomId, archive: archive);
    await _refresh(generation);
    return result;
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
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
    DateTime? periodStart,
    bool recordElectricity = true,
    bool recordWater = true,
  }) async {
    final generation = _generation;
    final reading = await _repository.addUtilityReading(
      roomId: roomId,
      electricityKwh: electricityKwh,
      waterM3: waterM3,
      note: note,
      initialElectricityPreviousReading: initialElectricityPreviousReading,
      initialWaterPreviousReading: initialWaterPreviousReading,
      periodStart: periodStart,
      recordElectricity: recordElectricity,
      recordWater: recordWater,
    );
    if (isClosed) return reading;
    await _refresh(generation);
    return reading;
  }

  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) async {
    final generation = _generation;
    await _repository.deleteUtilityReading(
      propertyId: propertyId,
      readingId: readingId,
    );
    await _refresh(generation);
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

  Future<void> _refresh([int? generation]) async {
    generation ??= _generation;
    if (isClosed) return;
    if (generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    final inventory = await _repository.getInventory();
    if (isClosed) return;
    if (generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    final current = state;
    if (current is RoomLoaded) {
      emit(current.copyWith(inventory: inventory));
    } else {
      emit(RoomLoaded(inventory: inventory));
    }
  }
}
