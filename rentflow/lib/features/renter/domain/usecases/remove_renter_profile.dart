import '../repositories/renter_repository.dart';

class RemoveRenterProfile {
  const RemoveRenterProfile(this._repository);

  final RenterRepository _repository;

  Future<String> call(String renterId) =>
      _repository.removeOrArchiveRenter(renterId);
}
