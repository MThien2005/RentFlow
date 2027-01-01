import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/payos_payment.dart';
import '../../domain/repositories/payos_payment_repository.dart';

sealed class PayosPaymentState {
  const PayosPaymentState();
}

class PayosPaymentInitial extends PayosPaymentState {
  const PayosPaymentInitial();
}

class PayosPaymentBusy extends PayosPaymentState {
  const PayosPaymentBusy();
}

class PayosOwnerChannelLoaded extends PayosPaymentState {
  const PayosOwnerChannelLoaded(this.channel);
  final PayosOwnerChannel channel;
}

class PayosCheckoutLoaded extends PayosPaymentState {
  const PayosCheckoutLoaded(this.invoiceId, this.checkout);
  final String invoiceId;
  final PayosCheckout checkout;
}

class PayosStatusLoaded extends PayosPaymentState {
  const PayosStatusLoaded(this.invoiceId, this.status);
  final String invoiceId;
  final PayosPaymentStatus status;
}

class PayosPaymentFailure extends PayosPaymentState {
  const PayosPaymentFailure(this.message);
  final String message;
}

class PayosPaymentCubit extends Cubit<PayosPaymentState> {
  PayosPaymentCubit(this._repository) : super(const PayosPaymentInitial());
  final PayosPaymentRepository _repository;

  Future<void> loadOwnerChannel() async {
    emit(const PayosPaymentBusy());
    try {
      emit(PayosOwnerChannelLoaded(await _repository.getOwnerChannel()));
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> connect({
    required String clientId,
    required String apiKey,
    required String checksumKey,
  }) async {
    emit(const PayosPaymentBusy());
    try {
      emit(
        PayosOwnerChannelLoaded(
          await _repository.connectOwnerChannel(
            clientId: clientId,
            apiKey: apiKey,
            checksumKey: checksumKey,
          ),
        ),
      );
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> setEnabled(bool enabled) async {
    emit(const PayosPaymentBusy());
    try {
      emit(PayosOwnerChannelLoaded(await _repository.setEnabled(enabled)));
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> disconnect() async {
    emit(const PayosPaymentBusy());
    try {
      await _repository.disconnect();
      emit(
        const PayosOwnerChannelLoaded(
          PayosOwnerChannel(
            connected: false,
            enabled: false,
            connectionStatus: 'DISCONNECTED',
          ),
        ),
      );
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> createCheckout(String invoiceId) async {
    if (state is PayosPaymentBusy) return;
    emit(const PayosPaymentBusy());
    try {
      emit(
        PayosCheckoutLoaded(
          invoiceId,
          await _repository.createCheckout(invoiceId),
        ),
      );
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> refreshStatus(String invoiceId) async {
    if (state is PayosPaymentBusy) return;
    emit(const PayosPaymentBusy());
    try {
      emit(
        PayosStatusLoaded(
          invoiceId,
          await _repository.getPaymentStatus(invoiceId),
        ),
      );
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  Future<void> cancelCheckout(String invoiceId) async {
    if (state is PayosPaymentBusy) return;
    emit(const PayosPaymentBusy());
    try {
      emit(
        PayosStatusLoaded(
          invoiceId,
          await _repository.cancelCheckout(invoiceId),
        ),
      );
    } catch (error) {
      emit(PayosPaymentFailure(_message(error)));
    }
  }

  static String _message(Object error) {
    if (error.toString().trim().isEmpty) {
      return 'Không thể hoàn tất thao tác thanh toán.';
    }
    return error.toString().replaceFirst('PayosApiException: ', '');
  }
}
