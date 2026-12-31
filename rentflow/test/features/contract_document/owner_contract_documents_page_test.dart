import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/usecases/owner_contract_usecases.dart';
import 'package:rentflow/features/contract_document/domain/entities/local_contract_document.dart';
import 'package:rentflow/features/contract_document/domain/repositories/contract_document_picker_repository.dart';
import 'package:rentflow/features/contract_document/domain/usecases/pick_local_contract_document.dart';
import 'package:rentflow/features/contract_document/presentation/bloc/contract_document_cubit.dart';
import 'package:rentflow/features/contract_document/presentation/pages/owner_contract_documents_page.dart';

void main() {
  testWidgets(
    'shows real contract selection and marks picked file as local only',
    (tester) async {
      final cubit = ContractDocumentCubit(
        GetOwnerContracts(_ContractRepository()),
        const PickLocalContractDocument(_LocalPicker()),
      )..load();
      addTearDown(cubit.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const OwnerContractDocumentsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chọn hợp đồng hiện có'), findsOneWidget);
      expect(find.text('Nhà trọ'), findsOneWidget);
      expect(find.text('Phòng'), findsOneWidget);
      expect(find.text('Hợp đồng hiện có'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tài liệu đã đính kèm'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('contract-documents-list')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ),
      );
      expect(find.text('Tài liệu đã đính kèm'), findsOneWidget);
      expect(
        find.textContaining('Không có tệp nào đã được tải lên.'),
        findsOneWidget,
      );

      await tester.drag(
        find.byKey(const ValueKey('contract-documents-list')),
        const Offset(0, 1200),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nhà trọ').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nhà TQB').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phòng').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phòng P301').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hợp đồng hiện có').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('CT-001 · Trần An').last);
      await tester.pumpAndSettle();
      expect(find.text('Trần An'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Chọn tệp trên thiết bị'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('contract-documents-list')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ),
      );
      await tester.ensureVisible(find.text('Chọn tệp trên thiết bị'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn tệp trên thiết bị'));
      await tester.pumpAndSettle();
      expect(find.text('hop-dong-da-ky.pdf'), findsOneWidget);
      expect(find.text('PDF · 2.0 KB · Chưa tải lên'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tải lên chưa khả dụng'),
        250,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('contract-documents-list')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ),
      );
      expect(find.text('Tải lên chưa khả dụng'), findsOneWidget);
      await tester.ensureVisible(find.text('Tải lên chưa khả dụng'));
      await tester.pumpAndSettle();
      final upload = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Tải lên chưa khả dụng'),
          matching: find.byWidgetPredicate(
            (widget) => widget is ButtonStyleButton,
          ),
        ),
      );
      expect(upload.onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

class _ContractRepository implements OwnerContractRepository {
  @override
  Future<OwnerContractDirectory> getDirectory() async => OwnerContractDirectory(
    properties: const [(id: 'property-1', name: 'Nhà TQB')],
    contracts: [
      OwnerContract(
        contractId: 'CT-001',
        contractEnded: false,
        createdAt: DateTime(2026, 1),
        createdByName: 'Owner',
        depositAmount: 1000000,
        endDate: DateTime(2027, 1),
        monthlyRent: 6500000,
        moveInDate: DateTime(2026, 1),
        startDate: DateTime(2026, 1),
        representativeTenantId: 'tenant-1',
        tenantName: 'Trần An',
        roomId: 'room-1',
        roomCode: 'P301',
        propertyId: 'property-1',
        propertyName: 'Nhà TQB',
        address: 'Địa chỉ',
        photoAsset: '',
        signedAt: DateTime(2026, 1),
      ),
    ],
  );

  @override
  Future<OwnerContract?> getContract(String contractId) async => null;

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async => null;

  @override
  Future<String> createContract(ContractDraft draft) async =>
      throw UnimplementedError();

  @override
  Future<void> terminateContract(ContractTerminationDraft draft) async =>
      throw UnimplementedError();
}

class _LocalPicker implements ContractDocumentPickerRepository {
  const _LocalPicker();

  @override
  Future<LocalContractDocument?> pickLocalContractDocument() async =>
      const LocalContractDocument(
        name: 'hop-dong-da-ky.pdf',
        extension: 'pdf',
        sizeBytes: 2048,
        path: '/device/hop-dong-da-ky.pdf',
      );
}
