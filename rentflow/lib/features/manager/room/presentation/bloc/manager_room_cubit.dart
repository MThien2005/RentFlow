import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../room/domain/entities/room_records.dart';
import '../../domain/repositories/manager_room_repository.dart';

sealed class ManagerRoomState {
  const ManagerRoomState();
}

final class ManagerRoomLoading extends ManagerRoomState {
  const ManagerRoomLoading();
}

final class ManagerRoomFailure extends ManagerRoomState {
  const ManagerRoomFailure(this.message);

  final String message;
}

final class ManagerRoomLoaded extends ManagerRoomState {
  const ManagerRoomLoaded({
    required this.inventory,
    this.query = '',
    this.status,
  });

  final RoomInventory inventory;
  final String query;
  final RoomStatus? status;

  int countOf(RoomStatus? filter) => filter == null
      ? inventory.rooms.length
      : inventory.rooms.where((room) => room.status == filter).length;

  List<RoomRecord> get visible {
    final text = query.trim().toLowerCase();
    return inventory.rooms.where((room) {
      final tenantName = inventory.tenants
          .where((tenant) => tenant.id == room.tenantId)
          .map((tenant) => tenant.fullName.toLowerCase())
          .join(' ');
      final matches =
          text.isEmpty ||
          room.code.toLowerCase().contains(text) ||
          tenantName.contains(text);
      return matches && (status == null || room.status == status);
    }).toList();
  }

  ManagerRoomLoaded copyWith({
    String? query,
    RoomStatus? status,
    bool clearStatus = false,
  }) => ManagerRoomLoaded(
    inventory: inventory,
    query: query ?? this.query,
    status: clearStatus ? null : status ?? this.status,
  );
}

class ManagerRoomCubit extends Cubit<ManagerRoomState> {
  ManagerRoomCubit(this._repository) : super(const ManagerRoomLoading());

  final ManagerRoomRepository _repository;

  Future<void> load() async {
    try {
      final inventory = await _repository.getInventory();
      final current = state;
      emit(
        current is ManagerRoomLoaded
            ? ManagerRoomLoaded(
                inventory: inventory,
                query: current.query,
                status: current.status,
              )
            : ManagerRoomLoaded(inventory: inventory),
      );
    } catch (error) {
      emit(ManagerRoomFailure('Không thể tải danh sách phòng: $error'));
    }
  }

  void search(String value) {
    final current = state;
    if (current is ManagerRoomLoaded) emit(current.copyWith(query: value));
  }

  void filter(RoomStatus? status) {
    final current = state;
    if (current is ManagerRoomLoaded) {
      emit(
        status == null
            ? current.copyWith(clearStatus: true)
            : current.copyWith(status: status),
      );
    }
  }
}

sealed class ManagerRoomDetailState {
  const ManagerRoomDetailState();
}

final class ManagerRoomDetailLoading extends ManagerRoomDetailState {
  const ManagerRoomDetailLoading();
}

final class ManagerRoomDetailFailure extends ManagerRoomDetailState {
  const ManagerRoomDetailFailure(this.message);

  final String message;
}

final class ManagerRoomDetailLoaded extends ManagerRoomDetailState {
  const ManagerRoomDetailLoaded(this.detail);

  final RoomDetail detail;
}

class ManagerRoomDetailCubit extends Cubit<ManagerRoomDetailState> {
  ManagerRoomDetailCubit(this._repository)
    : super(const ManagerRoomDetailLoading());

  final ManagerRoomRepository _repository;
  String? _roomId;

  Future<void> load(String roomId) async {
    _roomId = roomId;
    try {
      final detail = await _repository.getRoomDetail(roomId);
      emit(
        detail == null
            ? const ManagerRoomDetailFailure('Không tìm thấy phòng.')
            : ManagerRoomDetailLoaded(detail),
      );
    } catch (error) {
      emit(ManagerRoomDetailFailure('Không thể tải chi tiết phòng: $error'));
    }
  }

  Future<void> recordUtilityReading({
    required int electricityKwh,
    required int waterM3,
    required String note,
    required DateTime periodStart,
    int? initialElectricityPreviousReading,
    int? initialWaterPreviousReading,
  }) async {
    final roomId = _roomId;
    if (roomId == null) throw StateError('Không tìm thấy phòng.');
    await _repository.recordUtilityReading(
      roomId: roomId,
      electricityKwh: electricityKwh,
      waterM3: waterM3,
      note: note,
      periodStart: periodStart,
      initialElectricityPreviousReading: initialElectricityPreviousReading,
      initialWaterPreviousReading: initialWaterPreviousReading,
    );
    if (!isClosed) await load(roomId);
  }

  Future<void> deleteUtilityReading({
    required String propertyId,
    required String readingId,
  }) async {
    final roomId = _roomId;
    if (roomId == null) throw StateError('Không tìm thấy phòng.');
    await _repository.deleteUtilityReading(
      propertyId: propertyId,
      readingId: readingId,
    );
    if (!isClosed) await load(roomId);
  }
}
