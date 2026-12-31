import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';
import 'property_state.dart';

class PropertyCubit extends Cubit<PropertyState> {
  PropertyCubit(this._repository) : super(const PropertyLoading());

  final PropertyRepository _repository;
  int _generation = 0;
  bool _submitting = false;

  void reset() {
    _generation++;
    _submitting = false;
    emit(const PropertyLoading());
  }

  Future<void> load() async {
    if (_submitting) return;
    final generation = ++_generation;
    final previous = state;
    emit(const PropertyLoading());
    try {
      final portfolio = await _repository.getPortfolio();
      if (isClosed || generation != _generation) return;
      emit(
        previous is PropertyLoaded
            ? previous.copyWith(portfolio: portfolio)
            : PropertyLoaded(portfolio: portfolio),
      );
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(PropertyFailure('Không thể tải danh sách nhà trọ: $error'));
    }
  }

  void search(String value) {
    final current = state;
    if (current is PropertyLoaded) {
      emit(current.copyWith(searchQuery: value));
    }
  }

  void filterByStatus(PropertyStatus? status) {
    final current = state;
    if (current is PropertyLoaded) {
      emit(
        status == null
            ? current.copyWith(clearStatusFilter: true)
            : current.copyWith(statusFilter: status),
      );
    }
  }

  Future<PropertyDetail?> getPropertyDetail(String propertyId) =>
      _repository.getPropertyDetail(propertyId);

  Future<PropertyRecord> addProperty({
    required String name,
    required String address,
    required String ownerId,
    required int floorCount,
    required PropertyStatus status,
  }) async {
    return _submit((generation) async {
      final property = await _repository.addProperty(
        name: name,
        address: address,
        ownerId: ownerId,
        floorCount: floorCount,
        status: status,
      );
      await _refresh(generation);
      return property;
    });
  }

  Future<void> updateProperty(PropertyRecord property) async {
    await _submit((generation) async {
      await _repository.updateProperty(property);
      await _refresh(generation);
    });
  }

  Future<T> _submit<T>(Future<T> Function(int) action) async {
    if (_submitting) throw StateError('Đang lưu nhà trọ.');
    _submitting = true;
    final generation = _generation;
    final current = state;
    if (current is PropertyLoaded) emit(current.copyWith(submitting: true));
    try {
      final result = await action(generation);
      if (generation != _generation) {
        throw StateError('Phiên đăng nhập đã thay đổi.');
      }
      return result;
    } finally {
      if (generation == _generation) {
        _submitting = false;
        final current = state;
        if (!isClosed && current is PropertyLoaded) {
          emit(current.copyWith(submitting: false));
        }
      }
    }
  }

  Future<PropertyRemovalAction> deleteProperty(String propertyId) async {
    final action = await _repository.deleteProperty(propertyId);
    await _refresh(_generation);
    return action;
  }

  Future<void> _refresh(int generation) async {
    if (generation != _generation) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    final portfolio = await _repository.getPortfolio();
    if (generation != _generation || isClosed) {
      throw StateError('Phiên đăng nhập đã thay đổi.');
    }
    final current = state;
    if (current is PropertyLoaded) {
      emit(current.copyWith(portfolio: portfolio));
    } else {
      emit(PropertyLoaded(portfolio: portfolio));
    }
  }
}
