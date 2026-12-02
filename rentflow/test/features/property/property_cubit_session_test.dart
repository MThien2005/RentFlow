import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/domain/entities/property_portfolio.dart';
import 'package:rentflow/features/property/presentation/bloc/property_cubit.dart';
import 'package:rentflow/features/property/presentation/bloc/property_state.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

class _ControlledRepository extends MockPropertyRepository {
  _ControlledRepository() : super(dataSource: MockRoomDataSource());
  Completer<PropertyPortfolio>? loadPending;
  Completer<PropertyRecord>? writePending;
  bool failLoad = false;
  bool failWrite = false;

  @override
  Future<PropertyPortfolio> getPortfolio() {
    if (failLoad) return Future.error(StateError('Mất kết nối'));
    return loadPending?.future ?? super.getPortfolio();
  }

  @override
  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) {
    if (failWrite) return Future.error(StateError('Ghi thất bại'));
    return writePending?.future ??
        super.addProperty(
          name: name,
          address: address,
          ownerId: ownerId,
          floorCount: floorCount,
          status: status,
        );
  }
}

void main() {
  test('network failure is an error, not an empty portfolio', () async {
    final repository = _ControlledRepository()..failLoad = true;
    final cubit = PropertyCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state, isA<PropertyFailure>());
  });

  test('reset discards a pending previous-owner load', () async {
    final repository = _ControlledRepository();
    final oldPortfolio = await repository.getPortfolio();
    repository.loadPending = Completer<PropertyPortfolio>();
    final cubit = PropertyCubit(repository);
    addTearDown(cubit.close);
    final pending = cubit.load();
    cubit.reset();
    repository.loadPending!.complete(oldPortfolio);
    await pending;
    expect(cubit.state, isA<PropertyLoading>());
  });

  test('failed or concurrent writes do not report success', () async {
    final repository = _ControlledRepository();
    final cubit = PropertyCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    repository.failWrite = true;
    Future<PropertyRecord> add() => cubit.addProperty(
      name: 'Nhà',
      address: 'Địa chỉ',
      ownerId: 'owner',
      floorCount: 1,
      status: PropertyStatus.active,
    );
    await expectLater(add(), throwsStateError);
    expect((cubit.state as PropertyLoaded).submitting, isFalse);
    repository.failWrite = false;
    repository.writePending = Completer<PropertyRecord>();
    final pending = add();
    expect((cubit.state as PropertyLoaded).submitting, isTrue);
    await expectLater(add(), throwsStateError);
    repository.writePending!.completeError(StateError('Ghi thất bại'));
    await expectLater(pending, throwsStateError);
    expect((cubit.state as PropertyLoaded).submitting, isFalse);
  });

  test('a pending write cannot refresh a new session', () async {
    final repository = _ControlledRepository();
    final record = (await repository.getPortfolio()).inventory.properties.first;
    repository.writePending = Completer<PropertyRecord>();
    final cubit = PropertyCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    final pending = cubit.addProperty(
      name: 'Nhà',
      address: 'Địa chỉ',
      ownerId: 'owner',
      floorCount: 1,
      status: PropertyStatus.active,
    );
    cubit.reset();
    repository.writePending!.complete(record);
    await expectLater(pending, throwsStateError);
    expect(cubit.state, isA<PropertyLoading>());
  });
}
