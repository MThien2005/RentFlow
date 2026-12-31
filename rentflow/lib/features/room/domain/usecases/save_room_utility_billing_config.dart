import '../entities/room_records.dart';
import '../entities/room_utility_billing_config.dart';
import '../repositories/room_repository.dart';

/// Persists the room's utility calculation modes together with its room record.
///
/// Keeping this operation in the domain layer ensures both create/edit flows
/// use the same repository contract and never write Firestore from a widget.
class SaveRoomUtilityBillingConfig {
  const SaveRoomUtilityBillingConfig(this._repository);

  final RoomRepository _repository;

  Future<void> call({
    required RoomRecord room,
    required RoomUtilityBillingConfig config,
  }) => _repository.updateRoom(room.copyWith(utilityBilling: config));
}
