import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../contract/domain/entities/owner_contract.dart';
import '../../../contract/domain/usecases/owner_contract_usecases.dart';
import '../../domain/entities/local_contract_document.dart';
import '../../domain/usecases/pick_local_contract_document.dart';

sealed class ContractDocumentState {
  const ContractDocumentState();
}

final class ContractDocumentLoading extends ContractDocumentState {
  const ContractDocumentLoading();
}

final class ContractDocumentFailure extends ContractDocumentState {
  const ContractDocumentFailure(this.message);

  final String message;
}

final class ContractDocumentReady extends ContractDocumentState {
  const ContractDocumentReady({
    required this.directory,
    this.propertyId,
    this.roomId,
    this.contractId,
    this.localDocument,
    this.fileError,
  });

  final OwnerContractDirectory directory;
  final String? propertyId;
  final String? roomId;
  final String? contractId;
  final LocalContractDocument? localDocument;
  final String? fileError;

  List<({String id, String code})> get rooms {
    final ids = <String>{};
    return directory.contracts
        .where((item) => item.propertyId == propertyId && ids.add(item.roomId))
        .map((item) => (id: item.roomId, code: item.roomCode))
        .toList(growable: false);
  }

  List<OwnerContract> get contracts => directory.contracts
      .where((item) => item.propertyId == propertyId && item.roomId == roomId)
      .toList(growable: false);

  OwnerContract? get selectedContract {
    for (final contract in directory.contracts) {
      if (contract.contractId == contractId &&
          contract.propertyId == propertyId &&
          contract.roomId == roomId) {
        return contract;
      }
    }
    return null;
  }

  ContractDocumentReady copyWith({
    String? propertyId,
    bool clearProperty = false,
    String? roomId,
    bool clearRoom = false,
    String? contractId,
    bool clearContract = false,
    LocalContractDocument? localDocument,
    bool clearDocument = false,
    String? fileError,
    bool clearFileError = false,
  }) => ContractDocumentReady(
    directory: directory,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
    roomId: clearRoom ? null : roomId ?? this.roomId,
    contractId: clearContract ? null : contractId ?? this.contractId,
    localDocument: clearDocument ? null : localDocument ?? this.localDocument,
    fileError: clearFileError ? null : fileError ?? this.fileError,
  );
}

class ContractDocumentCubit extends Cubit<ContractDocumentState> {
  ContractDocumentCubit(this._getContracts, this._pickDocument)
    : super(const ContractDocumentLoading());

  final GetOwnerContracts _getContracts;
  final PickLocalContractDocument _pickDocument;

  Future<void> load() async {
    try {
      final directory = await _getContracts();
      if (isClosed) return;
      emit(ContractDocumentReady(directory: directory));
    } catch (_) {
      if (isClosed) return;
      emit(
        const ContractDocumentFailure(
          'Không thể tải danh sách hợp đồng. Vui lòng thử lại.',
        ),
      );
    }
  }

  void selectProperty(String? id) {
    final current = state;
    if (current is ContractDocumentReady) {
      emit(
        current.copyWith(
          propertyId: id,
          clearProperty: id == null,
          clearRoom: true,
          clearContract: true,
          clearFileError: true,
        ),
      );
    }
  }

  void selectRoom(String? id) {
    final current = state;
    if (current is ContractDocumentReady) {
      emit(
        current.copyWith(
          roomId: id,
          clearRoom: id == null,
          clearContract: true,
          clearFileError: true,
        ),
      );
    }
  }

  void selectContract(String? id) {
    final current = state;
    if (current is ContractDocumentReady) {
      emit(
        current.copyWith(
          contractId: id,
          clearContract: id == null,
          clearFileError: true,
        ),
      );
    }
  }

  Future<void> pickLocalDocument() async {
    if (state is! ContractDocumentReady) return;
    try {
      final document = await _pickDocument();
      final latest = state;
      if (isClosed || document == null || latest is! ContractDocumentReady) {
        return;
      }
      emit(latest.copyWith(localDocument: document, clearFileError: true));
    } on FormatException catch (error) {
      final latest = state;
      if (!isClosed && latest is ContractDocumentReady) {
        emit(latest.copyWith(fileError: error.message));
      }
    } catch (_) {
      final latest = state;
      if (!isClosed && latest is ContractDocumentReady) {
        emit(
          latest.copyWith(
            fileError: 'Không thể chọn tệp trên thiết bị. Vui lòng thử lại.',
          ),
        );
      }
    }
  }

  void clearLocalDocument() {
    final current = state;
    if (current is ContractDocumentReady) {
      emit(current.copyWith(clearDocument: true, clearFileError: true));
    }
  }
}
