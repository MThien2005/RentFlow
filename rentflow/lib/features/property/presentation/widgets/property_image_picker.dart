import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

typedef PickPropertyImage = Future<XFile?> Function();
typedef ReadPropertyImage = Future<Uint8List> Function(XFile file);

Future<XFile?> pickPropertyImage() => ImagePicker().pickImage(
  source: ImageSource.gallery,
  maxWidth: 1600,
  maxHeight: 1600,
  imageQuality: 82,
);

Future<Uint8List> readPropertyImage(XFile file) async {
  const maxBytes = 5 * 1024 * 1024;
  if (await file.length() > maxBytes) {
    throw const FormatException('Ảnh vượt quá 5 MB. Hãy chọn ảnh nhỏ hơn.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > maxBytes) {
    throw const FormatException('Ảnh vượt quá 5 MB. Hãy chọn ảnh nhỏ hơn.');
  }
  final jpeg =
      bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;
  final png =
      bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a;
  final webp =
      bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  if (!jpeg && !png && !webp) {
    throw const FormatException('Chỉ hỗ trợ ảnh JPEG, PNG hoặc WebP.');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width > 1600 || descriptor.height > 1600) {
        throw const FormatException('Ảnh vượt quá kích thước 1600 × 1600.');
      }
      final codec = await descriptor.instantiateCodec();
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
  return bytes;
}
