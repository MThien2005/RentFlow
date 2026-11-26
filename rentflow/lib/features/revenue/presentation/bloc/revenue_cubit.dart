import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../bill/domain/entities/owner_invoice.dart';
import '../../domain/entities/revenue_report.dart';
import '../../domain/usecases/get_revenue_report.dart';

sealed class RevenueState {
  const RevenueState();
}

final class RevenueLoading extends RevenueState {
  const RevenueLoading();
}

final class RevenueFailure extends RevenueState {
  const RevenueFailure(this.message);

  final String message;
}

final class RevenueLoaded extends RevenueState {
  const RevenueLoaded({
    required this.report,
    required this.directory,
    required this.kind,
    this.propertyId,
  });

  final RevenueReport report;
  final OwnerBillDirectory directory;
  final RevenuePeriodKind kind;
  final String? propertyId;
}

class RevenueCubit extends Cubit<RevenueState> {
  RevenueCubit(this._getReport, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(const RevenueLoading());

  final GetRevenueReport _getReport;
  final DateTime Function() _clock;
  RevenuePeriodKind _kind = RevenuePeriodKind.thisMonth;
  RevenuePeriod? _custom;
  String? _propertyId;

  RevenuePeriod _period() {
    final now = _clock();
    return switch (_kind) {
      RevenuePeriodKind.thisMonth => RevenuePeriod(
        start: DateTime(now.year, now.month),
        end: DateTime(now.year, now.month + 1),
      ),
      RevenuePeriodKind.lastMonth => RevenuePeriod(
        start: DateTime(now.year, now.month - 1),
        end: DateTime(now.year, now.month),
      ),
      RevenuePeriodKind.thisYear => RevenuePeriod(
        start: DateTime(now.year),
        end: DateTime(now.year + 1),
      ),
      RevenuePeriodKind.custom =>
        _custom ??
            RevenuePeriod(
              start: DateTime(now.year, now.month),
              end: DateTime(now.year, now.month + 1),
            ),
    };
  }

  Future<void> load() async {
    try {
      final result = await _getReport(_period(), propertyId: _propertyId);
      emit(
        RevenueLoaded(
          report: result.report,
          directory: result.directory,
          kind: _kind,
          propertyId: _propertyId,
        ),
      );
    } catch (error) {
      emit(RevenueFailure('Không thể tải doanh thu: $error'));
    }
  }

  Future<void> selectKind(RevenuePeriodKind kind) {
    _kind = kind;
    return load();
  }

  /// [from] and [to] are inclusive calendar days.
  Future<void> selectRange(DateTime from, DateTime to) {
    _kind = RevenuePeriodKind.custom;
    _custom = RevenuePeriod(
      start: DateTime(from.year, from.month, from.day),
      end: DateTime(to.year, to.month, to.day + 1),
    );
    return load();
  }

  Future<void> filterByProperty(String? propertyId) {
    _propertyId = propertyId;
    return load();
  }
}
