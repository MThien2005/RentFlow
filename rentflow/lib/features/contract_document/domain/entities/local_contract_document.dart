class LocalContractDocument {
  const LocalContractDocument({
    required this.name,
    required this.extension,
    required this.sizeBytes,
    this.path,
  });

  final String name;
  final String extension;
  final int sizeBytes;
  final String? path;
}
