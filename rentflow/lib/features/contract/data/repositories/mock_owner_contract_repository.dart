import '../../../renter/domain/entities/renter_records.dart';
import '../../../renter/domain/repositories/renter_repository.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/owner_contract.dart';
import '../../domain/repositories/owner_contract_repository.dart';

/// Joins each renter's latest contract with its room and property so that
/// active and ended contracts come from the same linked demo data.
class MockOwnerContractRepository implements OwnerContractRepository {
  MockOwnerContractRepository({
    required RoomRepository roomRepository,
    required RenterRepository renterRepository,
  }) : _roomRepository = roomRepository,
       _renterRepository = renterRepository;

  static const _ownerName = 'Chủ sở hữu';

  final RoomRepository _roomRepository;
  final RenterRepository _renterRepository;

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async =>
      throw UnsupportedError('Chức năng này chưa được kết nối.');

  @override
  Future<String> createContract(ContractDraft draft) async =>
      throw UnsupportedError('Chức năng này chưa được kết nối.');

  @override
  Future<void> terminateContract(ContractTerminationDraft draft) async =>
      throw UnsupportedError('Thanh lý hợp đồng cần Firestore thật.');

  @override
  Future<OwnerContractDirectory> getDirectory() async {
    final inventory = await _roomRepository.getInventory();
    final directory = await _renterRepository.getDirectory();
    final contracts = [
      for (final renter in directory.renters)
        if (_build(renter, inventory) case final contract?) contract,
    ]..sort((a, b) => b.moveInDate.compareTo(a.moveInDate));
    return OwnerContractDirectory(
      contracts: contracts,
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  @override
  Future<OwnerContract?> getContract(String contractId) async {
    final directory = await getDirectory();
    for (final contract in directory.contracts) {
      if (contract.contractId == contractId) return contract;
    }
    return null;
  }

  OwnerContract? _build(RenterProfile renter, RoomInventory inventory) {
    final record = renter.contract;
    if (record == null) return null;
    RoomRecord? room;
    for (final item in inventory.rooms) {
      if (item.id == renter.roomId) room = item;
    }
    PropertyRecord? property;
    for (final item in inventory.properties) {
      if (item.id == renter.propertyId) property = item;
    }
    final ended = record.state == RenterContractState.ended;
    return OwnerContract(
      contractId: record.id,
      contractEnded: ended,
      createdAt: record.signedAt,
      createdByName: _ownerName,
      depositAmount: record.depositVnd,
      endDate: record.endDate,
      monthlyRent: record.monthlyRentVnd,
      moveInDate: record.startDate,
      startDate: record.startDate,
      moveOutDate: ended ? record.endDate : null,
      representativeTenantId: renter.id,
      tenantName: renter.fullName,
      roomId: renter.roomId,
      roomCode: renter.roomCode,
      propertyId: renter.propertyId,
      propertyName: renter.propertyName,
      address: property?.address ?? '',
      photoAsset: room?.photoAsset ?? '',
      signedAt: record.signedAt,
    );
  }
}
