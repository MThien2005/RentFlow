import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/domain/repositories/invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/usecases/invoice_creation_usecases.dart';
import 'package:rentflow/features/bill/presentation/bloc/invoice_creation_cubit.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

class _DeferredCatalogRepository implements InvoiceCreationRepository {
  final completer = Completer<InvoiceCreationCatalog>();

  @override
  Future<InvoiceCreationCatalog> getCatalog({
    required String propertyId,
    DateTime? periodStart,
  }) => completer.future;

  @override
  Future<InvoiceRecord> createInvoice(InvoiceCreationRequest request) async =>
      throw UnimplementedError();

  @override
  Future<void> recordUtilityReadings({
    required String roomId,
    required DateTime periodStart,
    int? electricityPreviousReading,
    int? electricityCurrentReading,
    int? waterPreviousReading,
    int? waterCurrentReading,
  }) async {}
}

void main() {
  test(
    'catalog completion after Cubit close does not emit a new state',
    () async {
      final repository = _DeferredCatalogRepository();
      final cubit = InvoiceCreationCubit(
        getCatalog: GetInvoiceCreationCatalog(repository),
        createInvoice: CreateInvoice(repository),
        recordUtilityReadings: RecordInvoiceUtilityReadings(repository),
      );

      final loading = cubit.load('property');
      await cubit.close();
      repository.completer.complete(
        const InvoiceCreationCatalog(rooms: [], services: []),
      );
      await expectLater(loading, completes);
    },
  );
}
