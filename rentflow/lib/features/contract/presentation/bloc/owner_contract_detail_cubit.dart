import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_contract.dart';
import '../../domain/usecases/owner_contract_usecases.dart';

sealed class OwnerContractDetailState {
  const OwnerContractDetailState();
}

final class OwnerContractDetailLoading extends OwnerContractDetailState {
  const OwnerContractDetailLoading();
}

final class OwnerContractDetailFailure extends OwnerContractDetailState {
  const OwnerContractDetailFailure(this.message);

  final String message;
}

final class OwnerContractDetailLoaded extends OwnerContractDetailState {
  const OwnerContractDetailLoaded(this.contract);

  final OwnerContract contract;
}

class OwnerContractDetailCubit extends Cubit<OwnerContractDetailState> {
  OwnerContractDetailCubit(this._getContract, this.contractId)
    : super(const OwnerContractDetailLoading());

  final GetOwnerContract _getContract;
  final String contractId;

  Future<void> load() async {
    try {
      final contract = await _getContract(contractId);
      emit(
        contract == null
            ? const OwnerContractDetailFailure('Không tìm thấy hợp đồng.')
            : OwnerContractDetailLoaded(contract),
      );
    } catch (error) {
      emit(OwnerContractDetailFailure('Không thể tải hợp đồng: $error'));
    }
  }
}
