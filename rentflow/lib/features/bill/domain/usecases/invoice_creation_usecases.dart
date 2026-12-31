import '../entities/invoice_creation.dart';
import '../repositories/invoice_creation_repository.dart';
import '../../../room/domain/entities/room_records.dart';

class GetInvoiceCreationCatalog {
  const GetInvoiceCreationCatalog(this._repository);

  final InvoiceCreationRepository _repository;

  Future<InvoiceCreationCatalog> call({
    required String propertyId,
    DateTime? periodStart,
  }) =>
      _repository.getCatalog(propertyId: propertyId, periodStart: periodStart);
}

class CreateInvoice {
  const CreateInvoice(this._repository);

  final InvoiceCreationRepository _repository;

  Future<InvoiceRecord> call(InvoiceCreationRequest request) =>
      _repository.createInvoice(request);
}

class RecordInvoiceUtilityReadings {
  const RecordInvoiceUtilityReadings(this._repository);

  final InvoiceCreationRepository _repository;

  Future<void> call({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) => _repository.recordUtilityReadings(
    roomId: roomId,
    periodStart: periodStart,
    electricityPreviousReading: electricityPreviousReading,
    electricityCurrentReading: electricityCurrentReading,
    waterPreviousReading: waterPreviousReading,
    waterCurrentReading: waterCurrentReading,
  );
}
