import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/features/contract/domain/entities/owner_contract.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/usecases/owner_contract_usecases.dart';
import 'package:rentflow/features/contract_document/domain/entities/generated_contract_pdf.dart';
import 'package:rentflow/features/contract_document/domain/entities/local_contract_document.dart';
import 'package:rentflow/features/contract_document/domain/repositories/contract_document_picker_repository.dart';
import 'package:rentflow/features/contract_document/domain/repositories/contract_pdf_generation_repository.dart';
import 'package:rentflow/features/contract_document/domain/usecases/generate_contract_pdf.dart';
import 'package:rentflow/features/contract_document/domain/usecases/pick_local_contract_document.dart';
import 'package:rentflow/features/contract_document/presentation/bloc/contract_document_cubit.dart';
import 'package:rentflow/features/contract_document/presentation/pages/owner_contract_documents_page.dart';

void main() {
  testWidgets(
    'Owner selects the exact contract, generates, and sees review fields',
    (tester) async {
      final picker = _LocalPicker();
      final generator = _PdfGenerationRepository();
      final cubit = ContractDocumentCubit(
        GetOwnerContracts(_ContractRepository()),
        PickLocalContractDocument(picker),
        GenerateContractPdf(generator),
        ownerUid: 'owner-auth-uid',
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

      final chooseTemplate = find.text('Chọn mẫu PDF');
      await tester.ensureVisible(chooseTemplate);
      await tester.pumpAndSettle();
      await tester.tap(chooseTemplate);
      await tester.pumpAndSettle();
      expect(picker.requestedOwnerUid, 'owner-auth-uid');
      expect(find.text('hop-dong-mau.pdf'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Tạo PDF hợp đồng'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Tạo PDF hợp đồng'));
      await tester.pumpAndSettle();
      expect(generator.requestedContractId, 'CT-001');
      expect(find.text('Họ và tên người thuê'), findsOneWidget);
      expect(find.text('Xem trước, tải xuống hoặc chia sẻ'), findsOneWidget);
      expect(find.textContaining('Đã tạo bản PDF 1 trang'), findsOneWidget);
      expect(find.text('Giá thuê hàng tháng: đã điền'), findsOneWidget);
      expect(
        find.text(
          'Số điện thoại người thuê: đã nhận diện nhãn nhưng chưa xác định được vùng điền',
        ),
        findsOneWidget,
      );
      final previewButton = find.text('Xem trước, tải xuống hoặc chia sẻ');
      await tester.ensureVisible(previewButton);
      await tester.pumpAndSettle();
      await tester.tap(previewButton);
      await tester.pumpAndSettle();
      expect(find.text('Xem trước hợp đồng PDF'), findsOneWidget);
      expect(find.text('Mở xem trước PDF'), findsOneWidget);
      expect(find.text('Chia sẻ / Lưu vào Tệp'), findsOneWidget);
      expect(find.textContaining('chưa tải tệp lên kho lưu trữ trực tuyến'), findsOneWidget);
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
  String? requestedOwnerUid;

  @override
  Future<LocalContractDocument?> loadSavedContractDocument({
    required String ownerUid,
  }) async => null;

  @override
  Future<LocalContractDocument?> pickLocalContractDocument({
    required String ownerUid,
  }) async {
    requestedOwnerUid = ownerUid;
    return LocalContractDocument(
      name: 'hop-dong-mau.pdf',
      extension: 'pdf',
      sizeBytes: 8,
      bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
      path: '/device/template.pdf',
    );
  }

  @override
  Future<void> removeSavedContractDocument({required String ownerUid}) async {}
}

class _PdfGenerationRepository implements ContractPdfGenerationRepository {
  String? requestedContractId;

  @override
  Future<GeneratedContractPdf> generate({
    required String contractId,
    required List<int> templateBytes,
    Map<String, String> overrides = const {},
  }) async {
    requestedContractId = contractId;
    return GeneratedContractPdf(
      bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
      pageCount: 1,
      filledFields: const ['monthly_rent'],
      reviewFields: const ['tenant_name'],
      fieldStatuses: const {
        'monthly_rent': 'filled',
        'tenant_phone': 'position_not_found',
        'tenant_name': 'missing_data',
      },
    );
  }
}
