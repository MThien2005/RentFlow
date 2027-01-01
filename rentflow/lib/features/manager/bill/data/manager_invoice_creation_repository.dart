import '../../../bill/domain/entities/invoice_creation.dart';
import '../../../bill/domain/repositories/invoice_creation_repository.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../../assignment/domain/entities/manager_assignment.dart';
import '../../dashboard/domain/entities/manager_access.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/network/firebase_environment.dart';

class ManagerInvoiceCreationRepository implements InvoiceCreationRepository {
  const ManagerInvoiceCreationRepository({
    required InvoiceCreationRepository inner,
    required ManagerAccess access,
  }) : _inner = inner,
       _access = access;

  final InvoiceCreationRepository _inner;
  final ManagerAccess _access;

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) async {
    _access.require(ManagerPermission.bills);
    if (!_access.owns(propertyId)) {
      throw StateError('Không thể xem hóa đơn ngoài nhà trọ được giao.');
    }
    return _inner.getCatalog(propertyId: propertyId, periodStart: periodStart);
  }

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async {
    if (FirebaseEnvironment.useEmulators && kDebugMode) {
      debugPrint(
        '[invoice-issue] manager repository entered property=${request.propertyId} actor=${_access.assignment.id} owner=${_access.assignment.ownerId}',
      );
    }
    _access.require(ManagerPermission.bills);
    final propertyId = request.propertyId;
    if (propertyId == null || !_access.owns(propertyId)) {
      throw StateError('Không thể tạo hóa đơn ngoài nhà trọ được giao.');
    }
    _access.require(ManagerPermission.bills);
    try {
      final invoice = await _inner.createInvoice(request);
      if (FirebaseEnvironment.useEmulators && kDebugMode) {
        debugPrint(
          '[invoice-issue] manager repository returned committed invoice=${invoice.id}',
        );
      }
      return invoice;
    } catch (error, stackTrace) {
      if (FirebaseEnvironment.useEmulators && kDebugMode) {
        debugPrint('[invoice-issue] manager repository failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      rethrow;
    }
  }

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) async {
    _access.require(ManagerPermission.bills);
    _access.require(ManagerPermission.utilityReadings);
    if (!_access.owns(_access.propertyId)) {
      throw StateError('Không thể ghi chỉ số ngoài nhà trọ được giao.');
    }
    await _inner.recordUtilityReadings(
      roomId: roomId,
      periodStart: periodStart,
      electricityPreviousReading: electricityPreviousReading,
      electricityCurrentReading: electricityCurrentReading,
      waterPreviousReading: waterPreviousReading,
      waterCurrentReading: waterCurrentReading,
    );
  }
}
