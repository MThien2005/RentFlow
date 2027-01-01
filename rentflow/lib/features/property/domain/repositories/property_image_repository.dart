abstract interface class PropertyImageRepository {
  Future<Uri> upload({
    required String propertyId,
    required List<int> bytes,
    required String contentType,
  });
}
