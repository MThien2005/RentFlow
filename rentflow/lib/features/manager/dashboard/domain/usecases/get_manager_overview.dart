import '../../../../assignment/domain/entities/manager_assignment.dart';
import '../../../../bill/domain/repositories/owner_bill_repository.dart';
import '../../../../contract/domain/entities/owner_contract.dart';
import '../../../../contract/domain/repositories/owner_contract_repository.dart';
import '../../../../maintenance/domain/repositories/owner_maintenance_repository.dart';
import '../../../room/domain/repositories/manager_room_repository.dart';
import '../entities/manager_access.dart';
import '../entities/manager_overview.dart';

/// Builds the dashboard from the permission-scoped repositories. Sections the
/// Manager may not see are never requested.
class GetManagerOverview {
  const GetManagerOverview({
    required this.access,
    required this.rooms,
    required this.bills,
    required this.contracts,
    required this.maintenance,
  });

  final ManagerAccess access;
  final ManagerRoomRepository rooms;
  final OwnerBillRepository bills;
  final OwnerContractRepository contracts;
  final OwnerMaintenanceRepository maintenance;

  Future<ManagerOverview> call() async {
    final now = DateTime.now();
    final inventory = access.can(ManagerPermission.rooms)
        ? await rooms.getInventory()
        : null;

    final contractList = access.can(ManagerPermission.contracts)
        ? (await contracts.getDirectory()).contracts
        : null;

    final invoiceList = access.can(ManagerPermission.bills)
        ? (await bills.getDirectory()).invoices
        : null;

    final repairList = access.can(ManagerPermission.maintenance)
        ? (await maintenance.getDirectory()).requests
        : null;

    return ManagerOverview(
      rooms: inventory?.statisticsFor(inventory.rooms),
      activeContracts: contractList
          ?.where((c) => c.stateAt(now) != OwnerContractState.expired)
          .length,
      expiringContracts: [
        ...?contractList?.where(
          (c) => c.stateAt(now) == OwnerContractState.expiring,
        ),
      ],
      unpaidInvoices: [...?invoiceList?.where((invoice) => !invoice.paid)],
      openRepairs: repairList?.where((r) => !r.isFinished).length,
      recentRepairs: repairList == null
          ? const []
          : ([...repairList]
                  ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
                .take(3)
                .toList(),
      collectedVnd: invoiceList != null && access.can(ManagerPermission.revenue)
          ? invoiceList.fold<int>(0, (sum, i) => sum + i.paidAmount)
          : null,
    );
  }
}
