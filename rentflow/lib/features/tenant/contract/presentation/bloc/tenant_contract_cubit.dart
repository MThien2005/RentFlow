import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_active_contract.dart';
import '../../domain/usecases/get_active_tenant_contract.dart';

sealed class TenantContractState {
  const TenantContractState();
}

class TenantContractLoading extends TenantContractState {
  const TenantContractLoading();
}

class TenantContractLoaded extends TenantContractState {
  const TenantContractLoaded(this.contract);
  final TenantActiveContract contract;
}

class TenantContractEmpty extends TenantContractState {
  const TenantContractEmpty();
}

class TenantContractFailure extends TenantContractState {
  const TenantContractFailure();
}

class TenantContractCubit extends Cubit<TenantContractState> {
  TenantContractCubit(this._getActiveContract)
    : super(const TenantContractLoading());
  final GetActiveTenantContract _getActiveContract;

  Future<void> load(String tenantId) async {
    emit(const TenantContractLoading());
    try {
      final contract = await _getActiveContract(tenantId);
      if (isClosed) return;
      emit(
        contract == null
            ? const TenantContractEmpty()
            : TenantContractLoaded(contract),
      );
    } catch (error, stackTrace) {
      addError(error, stackTrace);
      if (!isClosed) emit(const TenantContractFailure());
    }
  }
}
