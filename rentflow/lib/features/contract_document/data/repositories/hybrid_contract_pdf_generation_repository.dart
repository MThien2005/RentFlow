import '../../domain/entities/generated_contract_pdf.dart';
import '../../domain/repositories/contract_pdf_generation_repository.dart';
import '../datasources/contract_document_api_data_source.dart';

class HybridContractPdfGenerationRepository
    implements ContractPdfGenerationRepository {
  const HybridContractPdfGenerationRepository(this.dataSource);

  final ContractDocumentApiDataSource dataSource;

  @override
  Future<GeneratedContractPdf> generate({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides = const {},
  }) => dataSource.generate(
    contractId: contractId,
    templateBytes: templateBytes,
    overrides: overrides,
  );
}
