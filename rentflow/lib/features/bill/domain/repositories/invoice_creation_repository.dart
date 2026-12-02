import '../entities/invoice_creation.dart';
import '../../../room/domain/entities/room_records.dart';

abstract interface class InvoiceCreationRepository {
  Future<InvoiceCreationCatalog> getCatalog({required String propertyId});

  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request);
}
