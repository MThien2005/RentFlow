import 'package:flutter/services.dart';

String formatVndDigits(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => '.',
);

String formatVnd(int value) => '${formatVndDigits(value)} đ';

int? parseVndAmount(String? value) =>
    int.tryParse((value ?? '').replaceAll(RegExp(r'\D'), ''));

class VndInputFormatter extends TextInputFormatter {
  const VndInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final selection = TextSelection(
      baseOffset: _formattedOffset(
        newValue.text,
        formatted,
        newValue.selection.baseOffset,
      ),
      extentOffset: _formattedOffset(
        newValue.text,
        formatted,
        newValue.selection.extentOffset,
      ),
      affinity: newValue.selection.affinity,
      isDirectional: newValue.selection.isDirectional,
    );

    return newValue.copyWith(
      text: formatted,
      selection: selection,
      composing: TextRange.empty,
    );
  }

  int _formattedOffset(String source, String formatted, int offset) {
    if (offset < 0) return offset;
    final safeOffset = offset > source.length ? source.length : offset;
    final digitCount = source
        .substring(0, safeOffset)
        .replaceAll(RegExp(r'\D'), '')
        .length;
    if (digitCount == 0) return 0;

    var found = 0;
    for (var index = 0; index < formatted.length; index++) {
      final codeUnit = formatted.codeUnitAt(index);
      if (codeUnit >= 48 && codeUnit <= 57 && ++found == digitCount) {
        return index + 1;
      }
    }
    return formatted.length;
  }
}

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
