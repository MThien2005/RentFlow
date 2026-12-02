import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/invoice_creation.dart';
import '../../domain/usecases/invoice_creation_usecases.dart';
import '../../../room/domain/entities/room_records.dart';

class InvoiceCreationState {
  const InvoiceCreationState({
    this.isLoading = false,
    this.isSaving = false,
    this.catalog,
    this.errorMessage,
  });

  final bool isLoading;
  final bool isSaving;
  final InvoiceCreationCatalog? catalog;
  final String? errorMessage;

  InvoiceCreationState copyWith({
    bool? isLoading,
    bool? isSaving,
    InvoiceCreationCatalog? catalog,
    String? errorMessage,
    bool clearError = false,
  }) => InvoiceCreationState(
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    catalog: catalog ?? this.catalog,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );
}

class InvoiceCreationCubit extends Cubit<InvoiceCreationState> {
  InvoiceCreationCubit({
    required GetInvoiceCreationCatalog getCatalog,
    required CreateInvoice createInvoice,
  }) : _getCatalog = getCatalog,
       _createInvoice = createInvoice,
       super(const InvoiceCreationState(isLoading: true));

  final GetInvoiceCreationCatalog _getCatalog;
  final CreateInvoice _createInvoice;

  Future<void> load(String propertyId) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final catalog = await _getCatalog(propertyId: propertyId);
      emit(
        state.copyWith(isLoading: false, catalog: catalog, clearError: true),
      );
    } catch (error) {
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Không thể tải dữ liệu hóa đơn: $error',
        ),
      );
    }
  }

  Future<InvoiceRecord?> save(InvoiceCreationRequest request) async {
    emit(state.copyWith(isSaving: true, clearError: true));
    try {
      final invoice = await _createInvoice(request);
      emit(state.copyWith(isSaving: false, clearError: true));
      return invoice;
    } catch (error) {
      emit(
        state.copyWith(
          isSaving: false,
          errorMessage: 'Không thể tạo hóa đơn: $error',
        ),
      );
      return null;
    }
  }
}
