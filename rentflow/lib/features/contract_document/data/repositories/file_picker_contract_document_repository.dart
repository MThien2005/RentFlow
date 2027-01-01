import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/entities/local_contract_document.dart';
import '../../domain/repositories/contract_document_picker_repository.dart';

const _maxTemplateBytes = 2 * 1024 * 1024;

class FilePickerContractDocumentRepository
    implements ContractDocumentPickerRepository {
  const FilePickerContractDocumentRepository();

  @override
  Future<LocalContractDocument?> pickLocalContractDocument({
    required String ownerUid,
  }) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: false,
      withReadStream: true,
      allowMultiple: false,
    );
    final file = result?.files.single;
    if (file == null) return null;
    if ((file.extension ?? '').toLowerCase() != 'pdf') {
      throw const FormatException('Chỉ hỗ trợ mẫu PDF có lớp văn bản.');
    }
    if (file.size > _maxTemplateBytes) {
      throw const FormatException(
        'PDF phải đọc được trên thiết bị và tối đa 2 MB.',
      );
    }
    final chunks = <int>[];
    final stream = file.readStream;
    if (stream != null) {
      await for (final chunk in stream) {
        if (chunks.length + chunk.length > _maxTemplateBytes) {
          throw const FormatException(
            'PDF phải đọc được trên thiết bị và tối đa 2 MB.',
          );
        }
        chunks.addAll(chunk);
      }
    } else if (file.path != null) {
      final byteStream = File(file.path!).openRead();
      await for (final chunk in byteStream) {
        if (chunks.length + chunk.length > _maxTemplateBytes) {
          throw const FormatException(
            'PDF phải đọc được trên thiết bị và tối đa 2 MB.',
          );
        }
        chunks.addAll(chunk);
      }
    }
    if (chunks.isEmpty) {
      throw const FormatException('Không thể đọc PDF từ thiết bị.');
    }
    final bytes = Uint8List.fromList(chunks);
    _validatePdfSignature(bytes);
    final directory = await _ownerDirectory(ownerUid);
    final saved = File(
      '${directory.path}${Platform.pathSeparator}template.pdf',
    );
    await saved.writeAsBytes(bytes, flush: true);
    return LocalContractDocument(
      name: file.name,
      extension: 'pdf',
      sizeBytes: bytes.length,
      bytes: bytes,
      path: saved.path,
    );
  }

  @override
  Future<LocalContractDocument?> loadSavedContractDocument({
    required String ownerUid,
  }) async {
    final directory = await _ownerDirectory(ownerUid);
    final file = File('${directory.path}${Platform.pathSeparator}template.pdf');
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxTemplateBytes) {
      await file.delete();
      return null;
    }
    try {
      _validatePdfSignature(bytes);
    } on FormatException {
      await file.delete();
      return null;
    }
    return LocalContractDocument(
      name: 'Mẫu hợp đồng PDF đã lưu trên thiết bị',
      extension: 'pdf',
      sizeBytes: bytes.length,
      bytes: bytes,
      path: file.path,
    );
  }

  @override
  Future<void> removeSavedContractDocument({required String ownerUid}) async {
    final directory = await _ownerDirectory(ownerUid);
    final file = File('${directory.path}${Platform.pathSeparator}template.pdf');
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<Directory> _ownerDirectory(String ownerUid) async {
    if (ownerUid.trim().isEmpty || ownerUid.contains('/')) {
      throw const FormatException(
        'Không xác định được tài khoản Owner hiện tại.',
      );
    }
    final root = await getApplicationSupportDirectory();
    final ownerKey = sha256.convert(ownerUid.codeUnits).toString();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}contract_templates${Platform.pathSeparator}$ownerKey',
    );
    await directory.create(recursive: true);
    return directory;
  }

  void _validatePdfSignature(List<int> bytes) {
    if (bytes.length < 8 ||
        bytes[0] != 0x25 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x44 ||
        bytes[3] != 0x46 ||
        bytes[4] != 0x2d) {
      throw const FormatException('Nội dung tệp không phải PDF hợp lệ.');
    }
  }
}
