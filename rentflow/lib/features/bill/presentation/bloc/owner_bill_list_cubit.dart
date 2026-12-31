import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_invoice.dart';
import '../../domain/usecases/owner_bill_usecases.dart';

enum OwnerBillFilter { all, paid, unpaid, overdue }

sealed class OwnerBillListState {
  const OwnerBillListState();
}

final class OwnerBillListLoading extends OwnerBillListState {
  const OwnerBillListLoading();
}

final class OwnerBillListFailure extends OwnerBillListState {
  const OwnerBillListFailure(this.message);

  final String message;
}

final class OwnerBillListLoaded extends OwnerBillListState {
  const OwnerBillListLoaded({
    required this.directory,
    this.query = '',
    this.filter = OwnerBillFilter.all,
    this.propertyId,
  });

  final OwnerBillDirectory directory;
  final String query;
  final OwnerBillFilter filter;
  final String? propertyId;

  List<OwnerInvoice> get visible {
    final text = query.trim().toLowerCase();
    final now = DateTime.now();
    return directory.invoices.where((invoice) {
      if (propertyId != null && invoice.propertyId != propertyId) return false;
      final state = invoice.stateAt(now);
      final matchesFilter = switch (filter) {
        OwnerBillFilter.all => true,
        OwnerBillFilter.paid => state == OwnerInvoiceState.paid,
        // "Chưa thanh toán" includes overdue invoices.
        OwnerBillFilter.unpaid => state != OwnerInvoiceState.paid,
        OwnerBillFilter.overdue => state == OwnerInvoiceState.overdue,
      };
      final matchesText =
          text.isEmpty ||
          invoice.code.toLowerCase().contains(text) ||
          invoice.tenantName.toLowerCase().contains(text) ||
          invoice.roomCode.toLowerCase().contains(text);
      return matchesFilter && matchesText;
    }).toList();
  }

  OwnerBillListLoaded copyWith({
    OwnerBillDirectory? directory,
    String? query,
    OwnerBillFilter? filter,
    String? propertyId,
    bool clearProperty = false,
  }) => OwnerBillListLoaded(
    directory: directory ?? this.directory,
    query: query ?? this.query,
    filter: filter ?? this.filter,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
  );
}

class OwnerBillListCubit extends Cubit<OwnerBillListState> {
  OwnerBillListCubit(this._getBills) : super(const OwnerBillListLoading());

  final GetOwnerBills _getBills;
  int _loadGeneration = 0;

  Future<void> load() async {
    final generation = ++_loadGeneration;
    try {
      final directory = await _getBills();
      if (isClosed || generation != _loadGeneration) return;
      final current = state;
      emit(
        current is OwnerBillListLoaded
            ? current.copyWith(directory: directory)
            : OwnerBillListLoaded(directory: directory),
      );
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(OwnerBillListFailure('Không thể tải danh sách hóa đơn: $error'));
    }
  }

  void search(String value) {
    final current = state;
    if (current is OwnerBillListLoaded) emit(current.copyWith(query: value));
  }

  void setFilter(OwnerBillFilter filter) {
    final current = state;
    if (current is OwnerBillListLoaded) emit(current.copyWith(filter: filter));
  }

  void filterByProperty(String? propertyId) {
    final current = state;
    if (current is OwnerBillListLoaded) {
      emit(
        propertyId == null
            ? current.copyWith(clearProperty: true)
            : current.copyWith(propertyId: propertyId),
      );
    }
  }
}
