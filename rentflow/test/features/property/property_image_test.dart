import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rentflow/features/property/presentation/widgets/property_editor_dialog.dart';
import 'package:rentflow/features/property/presentation/widgets/property_image_picker.dart';
import 'package:rentflow/features/property/presentation/widgets/property_ui.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

Future<void> _openEditor(
  WidgetTester tester, {
  required PickPropertyImage picker,
  ReadPropertyImage reader = readPropertyImage,
  PropertyRecord? property,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => PropertyEditorDialog(
                property: property,
                pickImage: picker,
                readImage: reader,
              ),
            ),
            child: const Text('Mở'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'choose, cancel replacement, replace and remove temporary preview',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var picks = 0;
      final replacement = Uint8List.fromList([..._png, 0]);
      await _openEditor(
        tester,
        picker: () async {
          picks++;
          if (picks == 2) return null;
          return XFile.fromData(_png, name: 'house.png');
        },
        reader: (_) async => picks == 1 ? _png : replacement,
      );
      await tester.tap(find.text('Chọn ảnh nhà trọ'));
      await tester.pumpAndSettle();
      expect(find.text('Thay ảnh'), findsOneWidget);
      expect(find.textContaining('chưa được lưu'), findsOneWidget);
      expect(
        find
            .byType(Image)
            .evaluate()
            .any((element) => (element.widget as Image).image is MemoryImage),
        isTrue,
      );
      await tester.tap(find.text('Thay ảnh'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa ảnh đã chọn'), findsOneWidget);
      await tester.tap(find.text('Thay ảnh'));
      await tester.pumpAndSettle();
      expect(picks, 3);
      expect(find.text('Xóa ảnh đã chọn'), findsOneWidget);
      final preview = tester.widget<Image>(
        find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is MemoryImage,
        ),
      );
      expect((preview.image as MemoryImage).bytes, replacement);
      await tester.tap(find.text('Xóa ảnh đã chọn'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn ảnh nhà trọ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picker errors are visible and do not clear a saved image', (
    tester,
  ) async {
    final property = PropertyRecord(
      id: 'one',
      name: 'Nhà',
      address: 'Địa chỉ',
      ownerId: 'owner',
      floorCount: 1,
      createdAt: null,
      status: PropertyStatus.active,
      photoAssets: ['https://example.invalid/house.jpg'],
    );
    await _openEditor(
      tester,
      property: property,
      picker: () async => throw PlatformException(code: 'photo_access_denied'),
    );
    await tester.tap(find.text('Thay ảnh'));
    await tester.pumpAndSettle();
    expect(find.textContaining('photo_access_denied'), findsOneWidget);
    expect(find.byType(PropertyPhoto), findsOneWidget);
    expect(find.text('Xóa ảnh đã chọn'), findsNothing);
  });

  testWidgets('network image failure shows placeholder', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PropertyPhoto(
          asset: 'https://example.invalid/missing.jpg',
          width: 80,
          height: 80,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.apartment_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'form identifies an unsaved preview without blocking property data',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      PropertyFormData? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<PropertyFormData>(
                    context: context,
                    builder: (_) => PropertyEditorDialog(
                      pickImage: () async =>
                          XFile.fromData(_png, name: 'house.png'),
                      readImage: (_) async => _png,
                    ),
                  );
                },
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn ảnh nhà trọ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Nhà kiểm thử');
      await tester.enterText(find.byType(TextFormField).at(1), 'Địa chỉ');
      await tester.tap(find.text('Thêm nhà trọ').last);
      await tester.pumpAndSettle();
      expect(result?.name, 'Nhà kiểm thử');
      expect(result?.hasUnstoredImage, isTrue);
    },
  );

  test('picker rejects invalid or oversized image data', () async {
    await expectLater(
      readPropertyImage(XFile.fromData(Uint8List.fromList([1, 2, 3]))),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      readPropertyImage(XFile.fromData(Uint8List(5 * 1024 * 1024 + 1))),
      throwsA(isA<FormatException>()),
    );
  });

  testWidgets('valid picker data is decoded before preview', (tester) async {
    final result = await tester.runAsync(
      () => readPropertyImage(XFile.fromData(_png, name: 'house.png')),
    );
    expect(result, _png);
  });

  test(
    'legacy, invalid and remote Property image values are handled safely',
    () {
      expect(FirestoreRoomDataSource.propertyImages(null), isEmpty);
      expect(FirestoreRoomDataSource.propertyImages(42), isEmpty);
      expect(
        FirestoreRoomDataSource.propertyImages('/local/house.jpg'),
        isEmpty,
      );
      expect(
        FirestoreRoomDataSource.propertyImages('https://example.invalid/a.jpg'),
        ['https://example.invalid/a.jpg'],
      );
    },
  );
}
