import '../entities/renter_records.dart';
import '../repositories/renter_repository.dart';

class GetRenterDetail {
  const GetRenterDetail(this._repository);

  final RenterRepository _repository;

  Future<RenterDetail?> call(String renterId) =>
      _repository.getDetail(renterId);
}
