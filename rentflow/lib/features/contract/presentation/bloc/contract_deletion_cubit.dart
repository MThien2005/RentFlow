import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/contract_deletion_preview.dart';
import '../../domain/usecases/contract_termination_api_usecases.dart';

class ContractDeletionCubit extends Cubit<bool> {
  ContractDeletionCubit(this._preview, this._delete) : super(false);
  final GetContractDeletionPreview _preview;
  final DeleteOrArchiveContract _delete;

  Future<ContractDeletionPreview> preview(String id) => _preview(id);

  Future<String> delete(String id, String reason) async {
    if (state) throw StateError('Thao tác đang được xử lý.');
    if (reason.trim().length < 2) {
      throw ArgumentError('Hãy nhập lý do xóa hợp đồng.');
    }
    emit(true);
    try {
      return await _delete(id, reason.trim());
    } finally {
      if (!isClosed) emit(false);
    }
  }
}
