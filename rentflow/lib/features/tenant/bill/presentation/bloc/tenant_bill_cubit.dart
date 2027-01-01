import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_bill_invoice.dart';
import '../../domain/usecases/get_tenant_invoices.dart';

/// `null` filter means all invoices.
typedef TenantBillFilter = TenantBillStatus?;

sealed class TenantBillState {
  const TenantBillState();
}

class TenantBillLoading extends TenantBillState {
  const TenantBillLoading();
}

class TenantBillFailure extends TenantBillState {
  const TenantBillFailure();
}

class TenantBillLoaded extends TenantBillState {
  const TenantBillLoaded(this.invoices, {this.filter});

  final List<TenantBillInvoice> invoices;
  final TenantBillFilter filter;

  int count(TenantBillFilter status) => status == null
      ? invoices.length
      : invoices.where((item) => item.status == status).length;

  List<TenantBillInvoice> get visible => filter == null
      ? invoices
      : invoices.where((item) => item.status == filter).toList();
}

class TenantBillCubit extends Cubit<TenantBillState> {
  TenantBillCubit(this._getInvoices) : super(const TenantBillLoading());
  final GetTenantInvoices _getInvoices;
  StreamSubscription<List<TenantBillInvoice>>? _subscription;

  Future<void> watch(String tenantId) async {
    await _subscription?.cancel();
    if (isClosed) return;
    emit(const TenantBillLoading());
    _subscription = _getInvoices
        .watch(tenantId)
        .listen(
          (invoices) {
            if (!isClosed) {
              final current = state;
              final filter = current is TenantBillLoaded
                  ? current.filter
                  : null;
              emit(TenantBillLoaded(invoices, filter: filter));
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (isClosed) return;
            addError(error, stackTrace);
            emit(const TenantBillFailure());
          },
        );
  }

  Future<void> load(String tenantId) async {
    if (isClosed) return;
    emit(const TenantBillLoading());
    try {
      final invoices = await _getInvoices(tenantId);
      if (!isClosed) emit(TenantBillLoaded(invoices));
    } catch (error, stackTrace) {
      if (isClosed) return;
      addError(error, stackTrace);
      emit(const TenantBillFailure());
    }
  }

  void select(TenantBillFilter filter) {
    if (isClosed) return;
    final current = state;
    if (current is TenantBillLoaded) {
      emit(TenantBillLoaded(current.invoices, filter: filter));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await super.close();
  }
}
