import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../contract/domain/entities/owner_contract.dart';
import '../../../contract/domain/usecases/owner_contract_usecases.dart';
import '../../domain/entities/generated_contract_pdf.dart';
import '../../domain/entities/local_contract_document.dart';
import '../../domain/usecases/generate_contract_pdf.dart';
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
    required this.ownerUid,
    this.propertyId,
    this.roomId,
    this.contractId,
    this.localDocument,
    this.generatedPdf,
    this.reviewFields = const [],
    this.overrides = const {},
    this.isGenerating = false,
    this.fileError,
  });

  final OwnerContractDirectory directory;
  final String ownerUid;
  final String? propertyId;
  final String? roomId;
  final String? contractId;
  final LocalContractDocument? localDocument;
  final GeneratedContractPdf? generatedPdf;
  final List<String> reviewFields;
  final Map<String, String> overrides;
  final bool isGenerating;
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
    GeneratedContractPdf? generatedPdf,
    bool clearGeneratedPdf = false,
    List<String>? reviewFields,
    Map<String, String>? overrides,
    bool? isGenerating,
    String? fileError,
    bool clearFileError = false,
  }) => ContractDocumentReady(
    directory: directory,
    ownerUid: ownerUid,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
    roomId: clearRoom ? null : roomId ?? this.roomId,
    contractId: clearContract ? null : contractId ?? this.contractId,
    localDocument: clearDocument ? null : localDocument ?? this.localDocument,
    generatedPdf: clearGeneratedPdf ? null : generatedPdf ?? this.generatedPdf,
    reviewFields: reviewFields ?? this.reviewFields,
    overrides: overrides ?? this.overrides,
    isGenerating: isGenerating ?? this.isGenerating,
    fileError: clearFileError ? null : fileError ?? this.fileError,
  );
}

class ContractDocumentCubit extends Cubit<ContractDocumentState> {
  ContractDocumentCubit(
    this._getContracts,
    this._pickDocument,
    this._generatePdf, {
    required this.ownerUid,
  }) : super(const ContractDocumentLoading());

  final GetOwnerContracts _getContracts;
  final PickLocalContractDocument _pickDocument;
  final GenerateContractPdf _generatePdf;
  final String ownerUid;

  Future<void> load() async {
    try {
      final results = await Future.wait<Object?>([
        _getContracts(),
        _pickDocument.loadSaved(ownerUid: ownerUid),
      ]);
      if (isClosed) return;
      emit(
        ContractDocumentReady(
          directory: results[0] as OwnerContractDirectory,
          ownerUid: ownerUid,
          localDocument: results[1] as LocalContractDocument?,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        const ContractDocumentFailure(
          'Không thể tải dữ liệu hợp đồng hoặc mẫu PDF đã lưu. Vui lòng thử lại.',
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
          clearGeneratedPdf: true,
          isGenerating: false,
          reviewFields: const [],
          overrides: const {},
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
          clearGeneratedPdf: true,
          isGenerating: false,
          reviewFields: const [],
          overrides: const {},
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
          clearGeneratedPdf: true,
          isGenerating: false,
          reviewFields: const [],
          overrides: const {},
          clearFileError: true,
        ),
      );
    }
  }

  Future<void> pickLocalDocument() async {
    final current = state;
    if (current is! ContractDocumentReady || current.isGenerating) return;
    try {
      final document = await _pickDocument(ownerUid: ownerUid);
      final latest = state;
      if (isClosed || document == null || latest is! ContractDocumentReady) {
        return;
      }
      emit(
        latest.copyWith(
          localDocument: document,
          clearGeneratedPdf: true,
          reviewFields: const [],
          overrides: const {},
          clearFileError: true,
        ),
      );
    } on FormatException catch (error) {
      _emitError(error.message);
    } catch (_) {
      _emitError('Không thể chọn tệp trên thiết bị. Vui lòng thử lại.');
    }
  }

  Future<void> generate({Map<String, String> overrides = const {}}) async {
    final current = state;
    final contract = current is ContractDocumentReady
        ? current.selectedContract
        : null;
    if (current is! ContractDocumentReady || current.isGenerating) return;
    if (contract == null) {
      return _emitError('Hãy chọn hợp đồng cần tạo tài liệu.');
    }
    final document = current.localDocument;
    if (document == null) return _emitError('Hãy chọn mẫu PDF trước.');
    emit(current.copyWith(isGenerating: true, clearFileError: true));
    try {
      final generated = await _generatePdf(
        contractId: contract.contractId,
        templateBytes: document.bytes,
        overrides: overrides,
      );
      final latest = state;
      if (isClosed ||
          latest is! ContractDocumentReady ||
          latest.contractId != contract.contractId) {
        return;
      }
      emit(
        latest.copyWith(
          generatedPdf: generated,
          reviewFields: generated.reviewFields,
          overrides: Map.unmodifiable(overrides),
          isGenerating: false,
          clearFileError: true,
        ),
      );
    } catch (error) {
      _emitError(_message(error));
    }
  }

  void updateOverride(String field, String value) {
    final current = state;
    if (current is! ContractDocumentReady || current.isGenerating) return;
    emit(
      current.copyWith(
        overrides: {...current.overrides, field: value},
        clearGeneratedPdf: true,
        clearFileError: true,
      ),
    );
  }

  Future<void> clearLocalDocument() async {
    final current = state;
    if (current is ContractDocumentReady && !current.isGenerating) {
      try {
        await _pickDocument.removeSaved(ownerUid: ownerUid);
        if (isClosed || state is! ContractDocumentReady) return;
        emit(
          (state as ContractDocumentReady).copyWith(
            clearDocument: true,
            clearGeneratedPdf: true,
            reviewFields: const [],
            overrides: const {},
            clearFileError: true,
          ),
        );
      } catch (_) {
        _emitError('Không thể xóa mẫu PDF đã lưu trên thiết bị.');
      }
    }
  }

  void _emitError(String message) {
    final current = state;
    if (!isClosed && current is ContractDocumentReady) {
      emit(current.copyWith(isGenerating: false, fileError: message));
    }
  }

  String _message(Object error) {
    final value = error.toString().replaceFirst('Bad state: ', '').trim();
    return value.isEmpty
        ? 'Không thể tạo PDF hợp đồng. Vui lòng thử lại.'
        : value;
  }
}
