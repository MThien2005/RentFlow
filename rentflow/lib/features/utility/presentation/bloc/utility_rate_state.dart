import '../../domain/entities/utility_rate.dart';

class UtilityRateState {
  const UtilityRateState({
    this.isLoading = false,
    this.isSaving = false,
    this.propertyId,
    this.rates = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final bool isSaving;
  final String? propertyId;
  final List<UtilityRate> rates;
  final String? errorMessage;

  UtilityRateState copyWith({
    bool? isLoading,
    bool? isSaving,
    String? propertyId,
    List<UtilityRate>? rates,
    String? errorMessage,
    bool clearError = false,
  }) => UtilityRateState(
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    propertyId: propertyId ?? this.propertyId,
    rates: rates ?? this.rates,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );
}
