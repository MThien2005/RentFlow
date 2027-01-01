import 'dart:typed_data';

class GeneratedContractPdf {
  const GeneratedContractPdf({
    required this.bytes,
    required this.pageCount,
    required this.filledFields,
    required this.reviewFields,
    this.fieldStatuses = const {},
  });

  final Uint8List bytes;
  final int pageCount;
  final List<String> filledFields;
  final List<String> reviewFields;
  final Map<String, String> fieldStatuses;
}
