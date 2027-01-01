import '../entities/generated_contract_pdf.dart';

abstract interface class ContractPdfGenerationRepository {
  Future<GeneratedContractPdf> generate({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides,
  });
}
