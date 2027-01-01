import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/owner_contract.dart';
import '../../domain/usecases/owner_contract_usecases.dart';

sealed class OwnerContractListState {
  const OwnerContractListState();
}

final class OwnerContractListLoading extends OwnerContractListState {
  const OwnerContractListLoading();
}

final class OwnerContractListFailure extends OwnerContractListState {
  const OwnerContractListFailure(this.message);

  final String message;
}

final class OwnerContractListLoaded extends OwnerContractListState {
  const OwnerContractListLoaded({
    required this.directory,
    this.query = '',
    this.state,
    this.propertyId,
    this.archivedOnly = false,
  });

  final OwnerContractDirectory directory;
  final String query;
  final OwnerContractState? state;
  final String? propertyId;
  final bool archivedOnly;

  List<OwnerContract> get visible {
    final text = query.trim().toLowerCase();
    final now = DateTime.now();
    return directory.contracts.where((contract) {
      if (propertyId != null && contract.propertyId != propertyId) return false;
      if (contract.archived != archivedOnly) return false;
      if (state != null && contract.stateAt(now) != state) return false;
      return text.isEmpty ||
          contract.contractId.toLowerCase().contains(text) ||
          contract.tenantName.toLowerCase().contains(text) ||
          contract.roomCode.toLowerCase().contains(text);
    }).toList();
  }

  OwnerContractListLoaded copyWith({
    OwnerContractDirectory? directory,
    String? query,
    OwnerContractState? state,
    bool clearState = false,
    String? propertyId,
    bool clearProperty = false,
    bool? archivedOnly,
  }) => OwnerContractListLoaded(
    directory: directory ?? this.directory,
    query: query ?? this.query,
    state: clearState ? null : state ?? this.state,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
    archivedOnly: archivedOnly ?? this.archivedOnly,
  );
}

class OwnerContractListCubit extends Cubit<OwnerContractListState> {
  OwnerContractListCubit(this._getContracts)
    : super(const OwnerContractListLoading());

  final GetOwnerContracts _getContracts;
  int _generation = 0;

  Future<void> load() async {
    final generation = ++_generation;
    if (state is OwnerContractListFailure) {
      emit(const OwnerContractListLoading());
    }
    try {
      final directory = await _getContracts();
      if (isClosed || generation != _generation) return;
      final current = state;
      emit(
        current is OwnerContractListLoaded
            ? current.copyWith(directory: directory)
            : OwnerContractListLoaded(directory: directory),
      );
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        OwnerContractListFailure('Không thể tải danh sách hợp đồng: $error'),
      );
    }
  }

  void search(String value) {
    final current = state;
    if (current is OwnerContractListLoaded) {
      emit(current.copyWith(query: value));
    }
  }

  void filterByState(OwnerContractState? value) {
    final current = state;
    if (current is OwnerContractListLoaded) {
      emit(
        value == null
            ? current.copyWith(clearState: true)
            : current.copyWith(state: value),
      );
    }
  }

  void filterByProperty(String? propertyId) {
    final current = state;
    if (current is OwnerContractListLoaded) {
      emit(
        propertyId == null
            ? current.copyWith(clearProperty: true)
            : current.copyWith(propertyId: propertyId),
      );
    }
  }

  void showArchived(bool value) {
    final current = state;
    if (current is OwnerContractListLoaded) {
      emit(current.copyWith(archivedOnly: value, clearState: true, clearProperty: true));
    }
  }
}
