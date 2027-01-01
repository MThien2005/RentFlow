import 'dart:typed_data';

class LocalContractDocument {
  const LocalContractDocument({
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.bytes,
    this.path,
  });

  final String name;
  final String extension;
  final int sizeBytes;
  final Uint8List bytes;
  final String? path;
}
