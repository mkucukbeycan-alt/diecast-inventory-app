import 'package:diecastinventory/tidy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every scale becomes "- 1/64 -"', () {
    final f = scaleFixes([
      '1-64',
      '1/64',
      '- 1/64 -',
      '1:43',
      ' 1 / 18 ',
      'Mixed',
      '',
    ]);
    expect(f, {
      '1-64': '- 1/64 -',
      '1/64': '- 1/64 -',
      '1:43': '- 1/43 -',
      ' 1 / 18 ': '- 1/18 -',
    });
  });
}
