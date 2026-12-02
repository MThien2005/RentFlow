import '../entities/invoice_creation.dart';
import '../repositories/invoice_creation_repository.dart';
import '../../../room/domain/entities/room_records.dart';

class GetInvoiceCreationCatalog {
  const GetInvoiceCreationCatalog(this._repository);

  final InvoiceCreationRepository _repository;

  Future<InvoiceCreationCatalog> call({required String propertyId}) =>
      _repository.getCatalog(propertyId: propertyId);
}

class CreateInvoice {
  const CreateInvoice(this._repository);

  final InvoiceCreationRepository _repository;

  Future<InvoiceRecord> call(InvoiceCreationRequest request) =>
      _repository.createInvoice(request);
}
