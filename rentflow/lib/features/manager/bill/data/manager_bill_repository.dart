import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../bill/domain/repositories/owner_bill_repository.dart';
import '../../../bill/data/repositories/firestore_owner_invoice_repository.dart';
import '../../room/domain/repositories/manager_room_repository.dart';
import '../../dashboard/domain/entities/manager_access.dart';

/// Invoices of the assigned property only, behind the `bills` permission.
class ManagerBillRepository implements OwnerBillRepository {
  const ManagerBillRepository(
    this._inner,
    this._access, {
    ManagerRoomRepository? rooms,
  }) : _rooms = rooms;

  final OwnerBillRepository _inner;
  final ManagerAccess _access;
  final ManagerRoomRepository? _rooms;

  @override
  Future<OwnerBillDirectory> getDirectory() async {
    _access.require(ManagerPermission.bills);
    if (_inner is FirestoreOwnerInvoiceRepository && _rooms != null) {
      return _inner.getManagerDirectory(
        ownerId: _access.assignment.ownerId,
        inventory: await _rooms.getInventory(),
      );
    }
    final directory = await _inner.getDirectory();
    return OwnerBillDirectory(
      invoices: [
        for (final invoice in directory.invoices)
          if (_access.owns(invoice.propertyId)) invoice,
      ],
      properties: [
        for (final property in directory.properties)
          if (_access.owns(property.id)) property,
      ],
    );
  }

  @override
  Future<OwnerInvoice?> getInvoice(String invoiceId) async {
    _access.require(ManagerPermission.bills);
    if (_inner is FirestoreOwnerInvoiceRepository && _rooms != null) {
      return _inner.getManagerInvoice(
        invoiceId: invoiceId,
        ownerId: _access.assignment.ownerId,
        inventory: await _rooms.getInventory(),
      );
    }
    final invoice = await _inner.getInvoice(invoiceId);
    return invoice != null && _access.owns(invoice.propertyId) ? invoice : null;
  }

  @override
  Stream<OwnerInvoice?> watchInvoice(String invoiceId) async* {
    // Manager detail remains scoped through the same assignment-aware read.
    // Owner and Tenant pages use native Firestore streams for live settlement
    // updates; this legacy Manager detail path emits its authorized snapshot.
    yield await getInvoice(invoiceId);
  }

  @override
  Future<void> deleteInvoice(String invoiceId, {required String reason}) async {
    throw const OwnerBillException('Manager không được xóa hóa đơn.');
  }

  @override
  Future<void> recordPayment({
    required String invoiceId,
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {
    throw const OwnerBillException(
      'Manager không được xác nhận hoặc ghi nhận thanh toán.',
    );
  }
}
