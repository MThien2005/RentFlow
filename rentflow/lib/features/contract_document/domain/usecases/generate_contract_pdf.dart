import '../entities/generated_contract_pdf.dart';
import '../repositories/contract_pdf_generation_repository.dart';

class GenerateContractPdf {
  const GenerateContractPdf(this._repository);

  final ContractPdfGenerationRepository _repository;

  Future<GeneratedContractPdf> call({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides = const {},
  }) => _repository.generate(
    contractId: contractId,
    templateBytes: templateBytes,
    overrides: overrides,
  );
}
