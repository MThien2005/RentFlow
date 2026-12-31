import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/utility_rate.dart';
import '../../domain/usecases/get_utility_rates.dart';
import '../../domain/usecases/set_utility_rate.dart';
import '../../domain/usecases/remove_utility_rate.dart';
import 'utility_rate_state.dart';

class UtilityRateCubit extends Cubit<UtilityRateState> {
  UtilityRateCubit({
    required GetUtilityRates getRates,
    required SetUtilityRate setRate,
    required RemoveUtilityRate removeRate,
  }) : _getRates = getRates,
       _setRate = setRate,
       _removeRate = removeRate,
       super(const UtilityRateState());

  final GetUtilityRates _getRates;
  final SetUtilityRate _setRate;
  final RemoveUtilityRate _removeRate;
  int _generation = 0;

  void reset() {
    _generation++;
    emit(const UtilityRateState());
  }

  Future<void> load(String propertyId) async {
    final generation = ++_generation;
    emit(
      state.copyWith(
        isLoading: true,
        propertyId: propertyId,
        rates: state.propertyId == propertyId ? state.rates : const [],
        clearError: true,
      ),
    );
    try {
      final rates = await _getRates(propertyId);
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(isLoading: false, rates: rates));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Không thể tải đơn giá: $error',
        ),
      );
    }
  }

  Future<UtilityRate?> updateRate({
    required String propertyId,
    required UtilityType type,
    required int unitPrice,
  }) async {
    final generation = ++_generation;
    emit(
      state.copyWith(isSaving: true, propertyId: propertyId, clearError: true),
    );
    late final UtilityRate saved;
    try {
      saved = await _setRate(
        propertyId: propertyId,
        type: type,
        unitPrice: unitPrice,
      );
    } catch (error) {
      if (isClosed || generation != _generation) return null;
      emit(
        state.copyWith(
          isSaving: false,
          errorMessage: 'Không thể cập nhật đơn giá: $error',
        ),
      );
      return null;
    }
    if (isClosed || generation != _generation) return null;
    final rates =
        <UtilityRate>[
          for (final rate in state.rates)
            if (rate.propertyId != propertyId ||
                rate.type != type ||
                !rate.isCurrent)
              rate
            else
              UtilityRate(
                id: rate.id,
                propertyId: rate.propertyId,
                type: rate.type,
                unitPrice: rate.unitPrice,
                effectiveFrom: rate.effectiveFrom,
                effectiveTo: saved.effectiveFrom,
                createdBy: rate.createdBy,
              ),
          if (!state.rates.any((rate) => rate.id == saved.id)) saved,
        ]..sort((first, second) {
          final typeOrder = first.type.index.compareTo(second.type.index);
          if (typeOrder != 0) return typeOrder;
          return second.effectiveFrom.compareTo(first.effectiveFrom);
        });
    emit(state.copyWith(isSaving: false, rates: rates, clearError: true));
    return saved;
  }

  Future<String?> removeRate({
    required String propertyId,
    required String rateId,
  }) async {
    final generation = ++_generation;
    emit(state.copyWith(isSaving: true, clearError: true));
    try {
      final action = await _removeRate(propertyId: propertyId, rateId: rateId);
      if (isClosed || generation != _generation) return null;
      emit(
        state.copyWith(
          isSaving: false,
          rates: state.rates
              .where((rate) => rate.id != rateId)
              .toList(growable: false),
        ),
      );
      return action;
    } catch (error) {
      if (isClosed || generation != _generation) return null;
      emit(
        state.copyWith(
          isSaving: false,
          errorMessage: 'Không thể xóa đơn giá: $error',
        ),
      );
      return null;
    }
  }
}
