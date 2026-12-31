import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_contract.dart';
import '../../domain/repositories/owner_contract_repository.dart';

sealed class OwnerContractCreateState {
  const OwnerContractCreateState();
}

final class OwnerContractCreateReady extends OwnerContractCreateState {
  const OwnerContractCreateReady();
}

final class OwnerContractCreateSaving extends OwnerContractCreateState {
  const OwnerContractCreateSaving();
}

final class OwnerContractCreateFailure extends OwnerContractCreateState {
  const OwnerContractCreateFailure(this.message);
  final String message;
}

final class OwnerContractCreateSuccess extends OwnerContractCreateState {
  const OwnerContractCreateSuccess(this.contractId);
  final String contractId;
}

class OwnerContractCreateCubit extends Cubit<OwnerContractCreateState> {
  OwnerContractCreateCubit(this._repository)
    : super(const OwnerContractCreateReady());

  final OwnerContractRepository _repository;

  Future<void> save(
    ContractDraft draft,
    Future<bool> Function(ContractTenant tenant) confirmReuse,
  ) async {
    if (state is OwnerContractCreateSaving) return;
    emit(const OwnerContractCreateSaving());
    try {
      final tenant = await _repository.findTenantByPhone(draft.tenantPhone);
      if (isClosed) return;
      if (tenant != null && !await confirmReuse(tenant)) {
        if (!isClosed) emit(const OwnerContractCreateReady());
        return;
      }
      if (isClosed) return;
      final id = await _repository.createContract(
        ContractDraft(
          propertyId: draft.propertyId,
          roomId: draft.roomId,
          tenantName: draft.tenantName,
          tenantPhone: draft.tenantPhone,
          endDate: draft.endDate,
          monthlyRent: draft.monthlyRent,
          depositAmount: draft.depositAmount,
          note: draft.note,
          reuseTenantId: tenant?.id,
        ),
      );
      if (!isClosed) emit(OwnerContractCreateSuccess(id));
    } catch (error) {
      if (!isClosed) {
        emit(OwnerContractCreateFailure('Không thể tạo hợp đồng: $error'));
      }
    }
  }
}
