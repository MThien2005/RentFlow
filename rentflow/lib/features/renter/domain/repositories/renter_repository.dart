import '../entities/renter_records.dart';

abstract interface class RenterRepository {
  Future<RenterDirectory> getDirectory();

  Future<RenterDetail?> getDetail(String renterId);

  Future<String> addRenter(RenterDraft draft);

  Future<void> updateRenter(String renterId, RenterDraft draft);

  Future<String> removeOrArchiveRenter(String renterId);
}
