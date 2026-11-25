import '../../../room/domain/entities/room_records.dart';
import '../entities/property_portfolio.dart';

abstract interface class PropertyRepository {
  Future<PropertyPortfolio> getPortfolio();

  Future<PropertyDetail?> getPropertyDetail(String propertyId);

  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  });

  Future<void> updateProperty(PropertyRecord property);

  Future<void> deleteProperty(String propertyId);
}
