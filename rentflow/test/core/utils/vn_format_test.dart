import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentflow/core/utils/vn_format.dart';

void main() {
  const formatter = VndInputFormatter();

  test('groups entered VND digits and preserves the caret', () {
    final result = formatter.formatEditUpdate(
      const TextEditingValue(),
      const TextEditingValue(
        text: '1000000',
        selection: TextSelection.collapsed(offset: 7),
      ),
    );

    expect(result.text, '1.000.000');
    expect(result.selection.extentOffset, 9);
    expect(parseVndAmount(result.text), 1000000);
  });

  test('keeps the caret beside the same digit when editing in the middle', () {
    final result = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '1.000',
        selection: TextSelection.collapsed(offset: 2),
      ),
      const TextEditingValue(
        text: '1.2000',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );

    expect(result.text, '12.000');
    expect(result.selection.extentOffset, 4);
  });
}
