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
    required MarkOwnerBillPaid markPaid,
    required this.invoiceId,
  }) : _getBill = getBill,
       _markPaid = markPaid,
       super(const OwnerBillDetailLoading());

  final GetOwnerBill _getBill;
  final MarkOwnerBillPaid _markPaid;
  final String invoiceId;

  Future<void> load() async {
    try {
      final invoice = await _getBill(invoiceId);
      emit(
        invoice == null
            ? const OwnerBillDetailFailure('Không tìm thấy hóa đơn.')
            : OwnerBillDetailLoaded(invoice: invoice),
      );
    } catch (error) {
      emit(OwnerBillDetailFailure('Không thể tải hóa đơn: $error'));
    }
  }

  Future<void> markPaid() async {
    final current = state;
    if (current is! OwnerBillDetailLoaded || current.updating) return;
    emit(OwnerBillDetailLoaded(invoice: current.invoice, updating: true));
    try {
      await _markPaid(invoiceId);
      final invoice = await _getBill(invoiceId);
      emit(
        OwnerBillDetailLoaded(
          invoice: invoice ?? current.invoice,
          notice: 'Đã đánh dấu hóa đơn là đã thanh toán.',
        ),
      );
    } catch (error) {
      emit(OwnerBillDetailLoaded(invoice: current.invoice, notice: '$error'));
    }
  }
}
