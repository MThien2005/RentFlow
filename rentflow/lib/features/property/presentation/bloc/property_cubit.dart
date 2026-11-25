import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';
import '../../domain/repositories/property_repository.dart';
import 'property_state.dart';

class PropertyCubit extends Cubit<PropertyState> {
  PropertyCubit(this._repository) : super(const PropertyLoading());

  final PropertyRepository _repository;

  Future<void> load() async {
    try {
      final portfolio = await _repository.getPortfolio();
      final previous = state;
      emit(
        previous is PropertyLoaded
            ? previous.copyWith(portfolio: portfolio)
            : PropertyLoaded(portfolio: portfolio),
      );
    } catch (error) {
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
    final property = await _repository.addProperty(
      name: name,
      address: address,
      ownerId: ownerId,
      floorCount: floorCount,
      status: status,
    );
    await _refresh();
    return property;
  }

  Future<void> updateProperty(PropertyRecord property) async {
    await _repository.updateProperty(property);
    await _refresh();
  }

  Future<void> deleteProperty(String propertyId) async {
    await _repository.deleteProperty(propertyId);
    await _refresh();
  }

  Future<void> _refresh() async {
    final portfolio = await _repository.getPortfolio();
    final current = state;
    if (current is PropertyLoaded) {
      emit(current.copyWith(portfolio: portfolio));
    } else {
      emit(PropertyLoaded(portfolio: portfolio));
    }
  }
}
