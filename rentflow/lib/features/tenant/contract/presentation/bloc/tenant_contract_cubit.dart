import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/tenant_active_contract.dart';
import '../../domain/usecases/get_tenant_contracts.dart';

sealed class TenantContractState {
  const TenantContractState();
}

class TenantContractLoading extends TenantContractState {
  const TenantContractLoading();
}

class TenantContractLoaded extends TenantContractState {
  const TenantContractLoaded(this.contracts);
  final List<TenantActiveContract> contracts;
}

class TenantContractEmpty extends TenantContractState {
  const TenantContractEmpty();
}

class TenantContractUnlinked extends TenantContractState {
  const TenantContractUnlinked();
}

class TenantContractFailure extends TenantContractState {
  const TenantContractFailure();
}

class TenantContractCubit extends Cubit<TenantContractState> {
  TenantContractCubit(this._getContracts)
    : super(const TenantContractLoading());
  final GetTenantContracts _getContracts;
  int _generation = 0;

  Future<void> load(String tenantId) async {
    final generation = ++_generation;
    emit(const TenantContractLoading());
    try {
      final result = await _getContracts(tenantId);
      if (isClosed || generation != _generation) return;
      emit(
        !result.hasLinkedProfile
            ? const TenantContractUnlinked()
            : result.contracts.isEmpty
            ? const TenantContractEmpty()
            : TenantContractLoaded(result.contracts),
      );
    } catch (error, stackTrace) {
      if (!isClosed && generation == _generation) {
        addError(error, stackTrace);
        emit(const TenantContractFailure());
      }
    }
  }
}
