import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/network/firebase_environment.dart';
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
    bool clearCatalog = false,
  }) => InvoiceCreationState(
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    catalog: clearCatalog ? null : catalog ?? this.catalog,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );
}

class InvoiceCreationCubit extends Cubit<InvoiceCreationState> {
  InvoiceCreationCubit({
    required GetInvoiceCreationCatalog getCatalog,
    required CreateInvoice createInvoice,
    required RecordInvoiceUtilityReadings recordUtilityReadings,
  }) : _getCatalog = getCatalog,
       _createInvoice = createInvoice,
       _recordUtilityReadings = recordUtilityReadings,
       super(const InvoiceCreationState(isLoading: true));

  final GetInvoiceCreationCatalog _getCatalog;
  final CreateInvoice _createInvoice;
  final RecordInvoiceUtilityReadings _recordUtilityReadings;
  int _loadGeneration = 0;

  Future<void> load(String propertyId, {DateTime? periodStart}) async {
    final generation = ++_loadGeneration;
    emit(state.copyWith(isLoading: true, clearError: true, clearCatalog: true));
    try {
      final catalog = await _getCatalog(
        propertyId: propertyId,
        periodStart: periodStart,
      );
      if (isClosed || generation != _loadGeneration) return;
      emit(
        state.copyWith(isLoading: false, catalog: catalog, clearError: true),
      );
    } catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Không thể tải dữ liệu hóa đơn: $error',
        ),
      );
    }
  }

  void applyUtilityRate({
    required String propertyId,
    required InvoiceUtilityRate rate,
  }) {
    if (isClosed) return;
    final catalog = state.catalog;
    if (catalog == null) return;
    emit(
      state.copyWith(
        catalog: catalog.withUtilityRate(propertyId: propertyId, rate: rate),
        clearError: true,
      ),
    );
  }

  void clearUtilityRate({
    required String propertyId,
    required InvoiceChargeType type,
  }) {
    if (isClosed || state.catalog == null) return;
    emit(
      state.copyWith(
        catalog: state.catalog!.withoutUtilityRate(
          propertyId: propertyId,
          type: type,
        ),
        clearError: true,
      ),
    );
  }

  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) => _recordUtilityReadings(
    roomId: roomId,
    periodStart: periodStart,
    electricityPreviousReading: electricityPreviousReading,
    electricityCurrentReading: electricityCurrentReading,
    waterPreviousReading: waterPreviousReading,
    waterCurrentReading: waterCurrentReading,
  );

  Future<InvoiceRecord?> save(InvoiceCreationRequest request) async {
    if (isClosed || state.isSaving) return null;
    if (FirebaseEnvironment.useEmulators && kDebugMode) {
      debugPrint(
        '[invoice-issue] cubit submitting room=${request.roomId} property=${request.propertyId}',
      );
    }
    emit(state.copyWith(isSaving: true, clearError: true));
    try {
      final invoice = await _createInvoice(request);
      if (FirebaseEnvironment.useEmulators && kDebugMode) {
        debugPrint('[invoice-issue] usecase returned invoice id=${invoice.id}');
      }
      if (isClosed) return invoice;
      emit(state.copyWith(isSaving: false, clearError: true));
      return invoice;
    } catch (error, stackTrace) {
      if (FirebaseEnvironment.useEmulators && kDebugMode) {
        debugPrint('[invoice-issue] usecase/repository failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (isClosed) return null;
      emit(
        state.copyWith(
          isSaving: false,
          errorMessage: 'Không thể tạo hóa đơn: ${_friendlyError(error)}',
        ),
      );
      return null;
    }
  }

  String _friendlyError(Object error) {
    if (error is StateError) return error.message.toString();
    if (error is FormatException) return error.message;
    final text = error.toString();
    return text.startsWith('Bad state: ')
        ? text.substring('Bad state: '.length)
        : text.startsWith('FormatException: ')
        ? text.substring('FormatException: '.length)
        : text;
  }
}
