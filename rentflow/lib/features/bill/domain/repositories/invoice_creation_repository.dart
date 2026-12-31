import '../entities/invoice_creation.dart';
import '../../../room/domain/entities/room_records.dart';

abstract interface class InvoiceCreationRepository {
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  });

  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request);

  /// Saves a confirmed meter reading entered in the invoice wizard. The data
  /// layer must still enforce the active Owner/Manager operation context.
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  });
}
