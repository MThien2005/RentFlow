import '../../../bill/domain/entities/invoice_creation.dart';
import '../../../bill/domain/repositories/invoice_creation_repository.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../room/domain/repositories/room_repository.dart';
import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../dashboard/domain/entities/manager_access.dart';

class ManagerInvoiceCreationRepository implements InvoiceCreationRepository {
  const ManagerInvoiceCreationRepository({
    required InvoiceCreationRepository inner,
    required RoomRepository rooms,
    required ManagerAccess access,
  }) : _inner = inner,
       _rooms = rooms,
       _access = access;

  final InvoiceCreationRepository _inner;
  final RoomRepository _rooms;
  final ManagerAccess _access;

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
  }) async {
    _access.require(ManagerPermission.bills);
    if (!_access.owns(propertyId)) {
      throw StateError('Không thể xem hóa đơn ngoài nhà trọ được giao.');
    }
    return _inner.getCatalog(propertyId: propertyId);
  }

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async {
    _access.require(ManagerPermission.bills);
    final room = await _rooms.getRoomDetail(request.roomId);
    if (room == null || !_access.owns(room.room.propertyId)) {
      throw StateError('Không thể tạo hóa đơn ngoài nhà trọ được giao.');
    }
    return _inner.createInvoice(request);
  }
}
