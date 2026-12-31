import 'package:file_picker/file_picker.dart';

import '../../domain/entities/local_contract_document.dart';
import '../../domain/repositories/contract_document_picker_repository.dart';

class FilePickerContractDocumentRepository
    implements ContractDocumentPickerRepository {
  const FilePickerContractDocumentRepository();

  @override
  Future<LocalContractDocument?> pickLocalContractDocument() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx'],
      withData: false,
      allowMultiple: false,
    );
    final file = result?.files.single;
    if (file == null) return null;
    final extension = (file.extension ?? '').toLowerCase();
    if (extension != 'pdf' && extension != 'docx') {
      throw const FormatException('Chỉ hỗ trợ tệp PDF hoặc DOCX.');
    }
    return LocalContractDocument(
      name: file.name,
      extension: extension,
      sizeBytes: file.size,
      path: file.path,
    );
  }
}
