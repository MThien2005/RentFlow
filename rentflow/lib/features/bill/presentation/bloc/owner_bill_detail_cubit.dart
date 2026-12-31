import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_invoice.dart';
import '../../domain/usecases/owner_bill_usecases.dart';

sealed class OwnerBillDetailState {
  const OwnerBillDetailState();
}

final class OwnerBillDetailLoading extends OwnerBillDetailState {
  const OwnerBillDetailLoading();
}

final class OwnerBillDetailFailure extends OwnerBillDetailState {
  const OwnerBillDetailFailure(this.message);

  final String message;
}

final class OwnerBillDetailLoaded extends OwnerBillDetailState {
  const OwnerBillDetailLoaded({
    required this.invoice,
    this.updating = false,
    this.notice,
  });

  final OwnerInvoice invoice;
  final bool updating;

  /// One-shot message shown as a snackbar after an action.
  final String? notice;
}

class OwnerBillDetailCubit extends Cubit<OwnerBillDetailState> {
  OwnerBillDetailCubit({
    required GetOwnerBill getBill,
    required RecordOwnerBillPayment recordPayment,
    required DeleteOwnerBill deleteBill,
    required this.invoiceId,
  }) : _getBill = getBill,
       _recordPayment = recordPayment,
       _deleteBill = deleteBill,
       super(const OwnerBillDetailLoading());

  final GetOwnerBill _getBill;
  final RecordOwnerBillPayment _recordPayment;
  final DeleteOwnerBill _deleteBill;
  final String invoiceId;
  StreamSubscription<OwnerInvoice?>? _watchSubscription;
  int _loadGeneration = 0;

  Future<void> watch() async {
    await _watchSubscription?.cancel();
    if (isClosed) return;
    emit(const OwnerBillDetailLoading());
    _watchSubscription = _getBill.watch(invoiceId).listen(
      (invoice) {
        if (isClosed) return;
        emit(
          invoice == null
              ? const OwnerBillDetailFailure('Không tìm thấy hóa đơn.')
              : OwnerBillDetailLoaded(invoice: invoice),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        if (isClosed) return;
        addError(error, stackTrace);
        emit(OwnerBillDetailFailure('Không thể tải hóa đơn: $error'));
      },
    );
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    try {
      final invoice = await _getBill(invoiceId);
      if (isClosed || generation != _loadGeneration) return;
      emit(
        invoice == null
            ? const OwnerBillDetailFailure('Không tìm thấy hóa đơn.')
            : OwnerBillDetailLoaded(invoice: invoice),
      );
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(OwnerBillDetailFailure('Không thể tải hóa đơn: $error'));
    }
  }

  Future<bool> recordPayment({
    required String paymentId,
    required int amount,
    required DateTime paidAt,
    required String note,
  }) async {
    final current = state;
    if (isClosed || current is! OwnerBillDetailLoaded || current.updating) {
      return false;
    }
    emit(OwnerBillDetailLoaded(invoice: current.invoice, updating: true));
    try {
      await _recordPayment(
        invoiceId: invoiceId,
        paymentId: paymentId,
        amount: amount,
        paidAt: paidAt,
        note: note,
      );
      if (isClosed) return false;
      final invoice = await _getBill(invoiceId);
      if (isClosed) return false;
      emit(
        OwnerBillDetailLoaded(
          invoice: invoice ?? current.invoice,
          notice: 'Đã ghi nhận khoản thanh toán tiền mặt.',
        ),
      );
      return true;
    } catch (error) {
      if (isClosed) return false;
      emit(OwnerBillDetailLoaded(invoice: current.invoice, notice: '$error'));
      return false;
    }
  }

  Future<bool> deleteInvoice({required String reason}) async {
    final current = state;
    if (isClosed || current is! OwnerBillDetailLoaded || current.updating) {
      return false;
    }
    emit(OwnerBillDetailLoaded(invoice: current.invoice, updating: true));
    try {
      await _deleteBill(invoiceId, reason: reason);
      return true;
    } catch (error) {
      if (isClosed) return false;
      emit(OwnerBillDetailLoaded(invoice: current.invoice, notice: '$error'));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _watchSubscription?.cancel();
    await super.close();
  }
}
