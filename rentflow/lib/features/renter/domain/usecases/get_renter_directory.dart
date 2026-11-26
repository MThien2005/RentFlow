import '../entities/renter_records.dart';
import '../repositories/renter_repository.dart';

class GetRenterDirectory {
  const GetRenterDirectory(this._repository);

  final RenterRepository _repository;

  Future<RenterDirectory> call() => _repository.getDirectory();
}
