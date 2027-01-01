import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../domain/entities/renter_records.dart';
import '../../domain/repositories/renter_repository.dart';
import '../datasources/mock_renter_data_source.dart';
import '../models/renter_extra_model.dart';

class MockRenterRepository implements RenterRepository {
  MockRenterRepository({
    required RoomRepository roomRepository,
    MockRenterDataSource? dataSource,
  }) : _roomRepository = roomRepository,
       _dataSource = dataSource ?? MockRenterDataSource();

  final RoomRepository _roomRepository;
  final MockRenterDataSource _dataSource;

  @override
  Future<RenterDirectory> getDirectory() async {
    final inventory = await _roomRepository.getInventory();
    final tenants = [...inventory.tenants, ..._dataSource.formerTenants];
    final renters = [
      for (final tenant in tenants)
        if (_profile(tenant, inventory) case final profile?) profile,
    ]..sort(_byStatusThenRoom);
    return RenterDirectory(
      renters: renters,
      properties: [
        for (final property in inventory.properties)
          RenterPropertyOption(id: property.id, name: property.name),
      ],
      vacantRooms: [
        for (final room in inventory.rooms)
          if (room.status == RoomStatus.vacant)
            RenterRoomOption(
              roomId: room.id,
              label: '${room.code} · ${_propertyName(inventory, room)}',
              rentVnd: room.rentVnd,
            ),
      ],
    );
  }

  @override
  Future<RenterDetail?> getDetail(String renterId) async {
    final inventory = await _roomRepository.getInventory();
    final tenants = [...inventory.tenants, ..._dataSource.formerTenants];
    final tenant = _firstWhereOrNull(tenants, (item) => item.id == renterId);
    if (tenant == null) return null;
    final profile = _profile(tenant, inventory);
    if (profile == null) return null;

    final contractIds = _contractsOf(tenant.id, inventory).map((c) => c.id);
    final invoices =
        [...inventory.invoices, ..._dataSource.formerInvoices]
            .where((invoice) => contractIds.contains(invoice.contractId))
            .toList()
          ..sort((a, b) => b.dueDate.compareTo(a.dueDate));

    return RenterDetail(
      profile: profile,
      invoices: [
        for (final invoice in invoices)
          RenterInvoice(
            id: invoice.id,
            billingPeriod: invoice.billingPeriod,
            amountVnd: invoice.amountVnd,
            dueDate: invoice.dueDate,
            paid: invoice.status == InvoiceStatus.paid,
          ),
      ],
      history: _history(profile, invoices),
    );
  }

  @override
  Future<String> addRenter(RenterDraft draft) async {
    final contract = await _roomRepository.createTenancy(
      roomId: draft.roomId!,
      fullName: draft.fullName.trim(),
      phone: draft.phone.trim(),
      depositVnd: draft.depositVnd,
    );
    _dataSource.saveExtra(contract.tenantId, _extra(draft));
    return contract.tenantId;
  }

  @override
  Future<void> updateRenter(String renterId, RenterDraft draft) async {
    final inventory = await _roomRepository.getInventory();
    final exists = [
      ...inventory.tenants,
      ..._dataSource.formerTenants,
    ].any((tenant) => tenant.id == renterId);
    if (!exists) throw const RenterException('Không tìm thấy người thuê.');
    _dataSource.saveExtra(renterId, _extra(draft));
  }

  @override
  Future<String> removeOrArchiveRenter(String renterId) => Future.error(
    const RenterException('Thao tác vòng đời chỉ khả dụng qua Backend thật.'),
  );

  RenterExtraModel _extra(RenterDraft draft) => RenterExtraModel(
    fullName: draft.fullName.trim(),
    phone: draft.phone.trim(),
    email: draft.email.trim(),
    birthDate: draft.birthDate,
    gender: draft.gender,
    nationalId: draft.nationalId.trim(),
    hometown: draft.hometown.trim(),
  );

  List<ContractRecord> _contractsOf(String tenantId, RoomInventory inventory) =>
      [
          ...inventory.contracts,
          ..._dataSource.formerContracts,
        ].where((contract) => contract.tenantId == tenantId).toList()
        ..sort((a, b) => b.endDate.compareTo(a.endDate));

  RenterProfile? _profile(TenantRecord tenant, RoomInventory inventory) {
    final room = _firstWhereOrNull(
      inventory.rooms,
      (item) => item.id == tenant.roomId,
    );
    if (room == null) return null;
    final contracts = _contractsOf(tenant.id, inventory);
    final record = contracts.isEmpty ? null : contracts.first;
    final former = _dataSource.isFormer(tenant.id);
    final contract = record == null
        ? null
        : RenterContract(
            id: record.id,
            state: former
                ? RenterContractState.ended
                : RenterContractState.active,
            signedAt: record.startDate,
            startDate: record.startDate,
            endDate: record.endDate,
            monthlyRentVnd: room.rentVnd,
            depositVnd: record.depositVnd,
          );
    final status = former
        ? RenterStatus.left
        : (contract != null &&
              contract.daysRemaining >= 0 &&
              contract.daysRemaining <= 45)
        ? RenterStatus.expiring
        : RenterStatus.renting;
    final extra = _dataSource.extraFor(tenant);
    return RenterProfile(
      id: tenant.id,
      fullName: extra.fullName ?? tenant.fullName,
      phone: extra.phone ?? tenant.phone,
      email: extra.email,
      birthDate: extra.birthDate,
      gender: extra.gender,
      nationalId: extra.nationalId,
      hometown: extra.hometown,
      status: status,
      roomId: room.id,
      roomCode: room.code,
      propertyId: room.propertyId,
      propertyName: _propertyName(inventory, room),
      moveInDate: record?.startDate ?? DateTime.now(),
      contract: contract,
    );
  }

  List<RenterHistoryEntry> _history(
    RenterProfile profile,
    List<InvoiceRecord> invoices,
  ) {
    final contract = profile.contract;
    return [
      if (contract != null) ...[
        RenterHistoryEntry(
          date: contract.signedAt,
          title: 'Ký hợp đồng ${contract.id}',
          description: 'Phòng ${profile.roomLabel}',
          kind: RenterHistoryKind.contract,
        ),
        RenterHistoryEntry(
          date: contract.startDate,
          title: 'Nhận phòng',
          description: 'Bắt đầu thuê phòng ${profile.roomCode}',
          kind: RenterHistoryKind.moveIn,
        ),
        if (profile.status == RenterStatus.left)
          RenterHistoryEntry(
            date: contract.endDate,
            title: 'Trả phòng',
            description: 'Kết thúc hợp đồng ${contract.id}',
            kind: RenterHistoryKind.moveOut,
          ),
      ],
      for (final invoice in invoices)
        RenterHistoryEntry(
          date: invoice.dueDate,
          title: invoice.status == InvoiceStatus.paid
              ? 'Thanh toán hóa đơn ${invoice.billingPeriod}'
              : 'Hóa đơn ${invoice.billingPeriod} chưa thanh toán',
          amountVnd: invoice.amountVnd,
          kind: invoice.status == InvoiceStatus.paid
              ? RenterHistoryKind.payment
              : RenterHistoryKind.overdue,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  int _byStatusThenRoom(RenterProfile a, RenterProfile b) {
    final left = (a.status == RenterStatus.left ? 1 : 0).compareTo(
      b.status == RenterStatus.left ? 1 : 0,
    );
    return left != 0 ? left : a.roomCode.compareTo(b.roomCode);
  }

  String _propertyName(RoomInventory inventory, RoomRecord room) =>
      _firstWhereOrNull(
        inventory.properties,
        (property) => property.id == room.propertyId,
      )?.name ??
      '';

  T? _firstWhereOrNull<T>(Iterable<T> values, bool Function(T) test) {
    for (final value in values) {
      if (test(value)) return value;
    }
    return null;
  }
}
