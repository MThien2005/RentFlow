import '../../../../bill/domain/entities/owner_invoice.dart';
import '../../../../contract/domain/entities/owner_contract.dart';
import '../../../../maintenance/domain/entities/owner_repair_request.dart';
import '../../../../room/domain/entities/room_records.dart';

/// Dashboard data. A section is null or empty when the Owner has not granted
/// the matching permission.
class ManagerOverview {
  const ManagerOverview({
    this.rooms,
    this.activeContracts,
    this.expiringContracts = const [],
    this.unpaidInvoices = const [],
    this.openRepairs,
    this.recentRepairs = const [],
    this.collectedVnd,
  });

  final RoomStatistics? rooms;
  final int? activeContracts;
  final List<OwnerContract> expiringContracts;
  final List<OwnerInvoice> unpaidInvoices;
  final int? openRepairs;
  final List<OwnerRepairRequest> recentRepairs;

  /// Sum of paid invoices; only loaded for Managers granted revenue access.
  final int? collectedVnd;
}
