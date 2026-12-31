import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_contract.dart';
import '../../domain/usecases/contract_termination_api_usecases.dart';

sealed class ContractEditState {
  const ContractEditState();
}

final class ContractEditIdle extends ContractEditState {
  const ContractEditIdle();
}

final class ContractEditSaving extends ContractEditState {
  const ContractEditSaving();
}

class ContractEditCubit extends Cubit<ContractEditState> {
  ContractEditCubit(this._update) : super(const ContractEditIdle());

  final UpdateOwnerContractTerms _update;

  Future<void> save(ContractTermsDraft draft) async {
    if (state is ContractEditSaving) return;
    emit(const ContractEditSaving());
    try {
      await _update(draft);
      emit(const ContractEditIdle());
    } catch (_) {
      emit(const ContractEditIdle());
      rethrow;
    }
  }
}
