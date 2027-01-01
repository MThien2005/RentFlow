import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/property_portfolio.dart';

sealed class PropertyState {
  const PropertyState();
}

final class PropertyLoading extends PropertyState {
  const PropertyLoading();
}

final class PropertyLoaded extends PropertyState {
  const PropertyLoaded({
    required this.portfolio,
    this.searchQuery = '',
    this.statusFilter,
    this.submitting = false,
  });

  final PropertyPortfolio portfolio;
  final String searchQuery;
  final PropertyStatus? statusFilter;
  final bool submitting;

  List<PropertySummary> get visibleProperties {
    final query = searchQuery.trim().toLowerCase();
    return portfolio.summaries.where((summary) {
      final property = summary.property;
      return (query.isEmpty ||
              property.name.toLowerCase().contains(query) ||
              property.address.toLowerCase().contains(query)) &&
          (statusFilter == null || property.status == statusFilter);
    }).toList();
  }

  PropertyLoaded copyWith({
    PropertyPortfolio? portfolio,
    String? searchQuery,
    PropertyStatus? statusFilter,
    bool clearStatusFilter = false,
    bool? submitting,
  }) {
    return PropertyLoaded(
      portfolio: portfolio ?? this.portfolio,
      searchQuery: searchQuery ?? this.searchQuery,
      statusFilter: clearStatusFilter
          ? null
          : statusFilter ?? this.statusFilter,
      submitting: submitting ?? this.submitting,
    );
  }
}

final class PropertyFailure extends PropertyState {
  const PropertyFailure(this.message);

  final String message;
}
