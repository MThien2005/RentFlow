import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/renter/domain/entities/renter_records.dart';
import 'package:rentflow/features/renter/domain/repositories/renter_repository.dart';
import 'package:rentflow/features/renter/domain/usecases/get_renter_directory.dart';
import 'package:rentflow/features/renter/presentation/bloc/renter_list_cubit.dart';

class _Repository implements RenterRepository {
  _Repository(this.directory);

  RenterDirectory directory;
  Object? failure;
  Completer<RenterDirectory>? pendingDirectory;

  @override
  Future<RenterDirectory> getDirectory() async {
    if (pendingDirectory != null) return pendingDirectory!.future;
    if (failure case final error?) throw error;
    return directory;
  }

  @override
  Future<RenterDetail?> getDetail(String renterId) async => null;

  @override
  Future<String> addRenter(RenterDraft draft) async =>
      throw UnimplementedError();

  @override
  Future<void> updateRenter(String renterId, RenterDraft draft) async =>
      throw UnimplementedError();

  @override
  Future<String> removeOrArchiveRenter(String renterId) async => 'DELETED';
}

RenterProfile renter({
  required String id,
  required String name,
  required String phone,
  required String roomCode,
  required String propertyId,
  required RenterStatus status,
  List<String> roomCodes = const [],
  List<String> propertyIds = const [],
}) => RenterProfile(
  id: id,
  fullName: name,
  phone: phone,
  email: '',
  birthDate: null,
  gender: null,
  nationalId: '',
  hometown: '',
  status: status,
  roomId: '',
  roomCode: roomCode,
  propertyId: propertyId,
  propertyName: '',
  moveInDate: null,
  roomCodes: roomCodes,
  propertyIds: propertyIds,
);

RenterDirectory directory(List<RenterProfile> renters) => RenterDirectory(
  renters: renters,
  properties: const [
    RenterPropertyOption(id: 'house-a', name: 'Nhà A'),
    RenterPropertyOption(id: 'house-b', name: 'Nhà B'),
  ],
  vacantRooms: const [],
);

void main() {
  test(
    'search matches names, normalized phone numbers and room codes',
    () async {
      final repository = _Repository(
        directory([
          renter(
            id: 'tenant-a',
            name: 'Nguyễn Văn An',
            phone: '090 123 4567',
            roomCode: 'A01',
            propertyId: 'house-a',
            status: RenterStatus.renting,
            roomCodes: const ['A01', 'B02'],
            propertyIds: const ['house-a', 'house-b'],
          ),
          renter(
            id: 'tenant-b',
            name: 'Trần Minh Bình',
            phone: '0912345678',
            roomCode: 'C03',
            propertyId: 'house-a',
            status: RenterStatus.left,
          ),
        ]),
      );
      final cubit = RenterListCubit(GetRenterDirectory(repository));
      addTearDown(cubit.close);
      await cubit.load();

      cubit.search('nguyễn văn');
      expect((cubit.state as RenterListLoaded).visible.map((r) => r.id), [
        'tenant-a',
      ]);
      cubit.search('090123');
      expect((cubit.state as RenterListLoaded).visible.map((r) => r.id), [
        'tenant-a',
      ]);
      cubit.search('B02');
      expect((cubit.state as RenterListLoaded).visible.map((r) => r.id), [
        'tenant-a',
      ]);
      cubit.search('no match');
      expect((cubit.state as RenterListLoaded).visible, isEmpty);
    },
  );

  test(
    'property filtering includes a tenant with contracts in multiple homes',
    () async {
      final repository = _Repository(
        directory([
          renter(
            id: 'tenant-a',
            name: 'Nguyễn Văn An',
            phone: '0901234567',
            roomCode: 'A01',
            propertyId: 'house-a',
            status: RenterStatus.renting,
            roomCodes: const ['A01', 'B02'],
            propertyIds: const ['house-a', 'house-b'],
          ),
          renter(
            id: 'tenant-b',
            name: 'Trần Minh Bình',
            phone: '0912345678',
            roomCode: 'C03',
            propertyId: 'house-a',
            status: RenterStatus.left,
          ),
        ]),
      );
      final cubit = RenterListCubit(GetRenterDirectory(repository));
      addTearDown(cubit.close);
      await cubit.load();

      cubit.filterByProperty('house-b');
      final state = cubit.state as RenterListLoaded;
      expect(state.scoped.map((r) => r.id), ['tenant-a']);
      expect(state.countOf(null), 1);
      cubit.filterByStatus(RenterStatus.renting);
      expect((cubit.state as RenterListLoaded).visible.map((r) => r.id), [
        'tenant-a',
      ]);
    },
  );

  test(
    'repository failures remain errors rather than an empty directory',
    () async {
      final repository = _Repository(directory(const []))
        ..failure = StateError('permission-denied');
      final cubit = RenterListCubit(GetRenterDirectory(repository));
      addTearDown(cubit.close);

      await cubit.load();

      expect(cubit.state, isA<RenterListFailure>());
      expect(
        (cubit.state as RenterListFailure).message,
        contains('permission-denied'),
      );
    },
  );

  test('load safely ignores success or failure after the Cubit closes', () async {
    for (final fails in [false, true]) {
      final repository = _Repository(directory(const []))
        ..pendingDirectory = Completer<RenterDirectory>();
      final cubit = RenterListCubit(GetRenterDirectory(repository));
      final loading = cubit.load();

      await cubit.close();
      if (fails) {
        repository.pendingDirectory!.completeError(
          StateError('request completed after close'),
        );
      } else {
        repository.pendingDirectory!.complete(directory(const []));
      }

      await expectLater(loading, completes);
    }
  });
}
