import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../bill/domain/entities/owner_invoice.dart';
import '../../../bill/domain/usecases/owner_bill_usecases.dart';
import '../../domain/entities/contract_termination_preview.dart';
import '../../domain/entities/owner_contract.dart';
import '../../domain/usecases/contract_termination_api_usecases.dart';
import '../../domain/usecases/owner_contract_usecases.dart';

sealed class ContractTerminationState {
  const ContractTerminationState();
}

final class ContractTerminationLoading extends ContractTerminationState {
  const ContractTerminationLoading();
}

final class ContractTerminationReady extends ContractTerminationState {
  const ContractTerminationReady({
    required this.contract,
    required this.outstandingInvoices,
    required this.invoices,
    required this.preview,
  });

  final OwnerContract contract;
  final List<OwnerInvoice> outstandingInvoices;

  /// All issued invoices for this contract, including paid invoices. The
  /// termination page uses this to keep the final invoice visible after the
  /// invoice wizard returns and the outstanding list becomes empty.
  final List<OwnerInvoice> invoices;
  final ContractTerminationPreview preview;
}

final class ContractTerminationSaving extends ContractTerminationState {
  const ContractTerminationSaving(this.contract);

  final OwnerContract contract;
}

final class ContractTerminationFailure extends ContractTerminationState {
  const ContractTerminationFailure(this.message, {this.contract});

  final String message;
  final OwnerContract? contract;
}

final class ContractTerminationSuccess extends ContractTerminationState {
  const ContractTerminationSuccess();
}

class ContractTerminationCubit extends Cubit<ContractTerminationState> {
  ContractTerminationCubit({
    required this.contractId,
    required GetOwnerContract getContract,
    required GetOwnerBills getBills,
    required GetContractTerminationPreview getPreview,
    required SubmitContractTermination terminate,
  }) : _getContract = getContract,
       _getBills = getBills,
       _getPreview = getPreview,
       _terminate = terminate,
       super(const ContractTerminationLoading());

  final String contractId;
  final GetOwnerContract _getContract;
  final GetOwnerBills _getBills;
  final GetContractTerminationPreview _getPreview;
  final SubmitContractTermination _terminate;

  Future<void> load() async {
    emit(const ContractTerminationLoading());
    try {
      final contract = await _getContract(contractId);
      if (contract == null) {
        emit(const ContractTerminationFailure('Không tìm thấy hợp đồng.'));
        return;
      }
      final directory = await _getBills();
      final preview = await _getPreview(contractId);
      if (preview.contractId != contractId) {
        throw StateError('Backend trả về trạng thái của hợp đồng khác.');
      }
      final outstanding = directory.invoices
          .where(
            (invoice) =>
                invoice.contractId == contractId && invoice.remaining > 0,
          )
          .toList(growable: false);
      final invoices = directory.invoices
          .where((invoice) => invoice.contractId == contractId)
          .toList(growable: false);
      emit(
        ContractTerminationReady(
          contract: contract,
          outstandingInvoices: outstanding,
          invoices: invoices,
          preview: preview,
        ),
      );
    } catch (error) {
      emit(
        ContractTerminationFailure(
          'Không thể kiểm tra hợp đồng và hóa đơn: $error',
        ),
      );
    }
  }

  Future<void> terminate(ContractTerminationDraft draft) async {
    final current = state;
    if (current is! ContractTerminationReady) return;
    if (current.outstandingInvoices.isNotEmpty) {
      emit(
        ContractTerminationFailure(
          'Cần xử lý các hóa đơn còn số dư trước khi thanh lý.',
          contract: current.contract,
        ),
      );
      return;
    }
    emit(ContractTerminationSaving(current.contract));
    try {
      await _terminate(draft);
      emit(const ContractTerminationSuccess());
    } catch (error) {
      emit(
        ContractTerminationFailure(
          'Không thể thanh lý hợp đồng: $error',
          contract: current.contract,
        ),
      );
    }
  }
}
