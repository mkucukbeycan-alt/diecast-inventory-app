import 'package:diecastinventory/tidy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scales follow the most used separator', () {
    final f = scaleFixes([
      '1-64',
      '1-64',
      '1-64',
      '1/64',
      '- 1/64 -',
      '1-43',
      '1/18',
      'Mixed',
      '',
    ]);
    expect(f, {'1/64': '1-64', '- 1/64 -': '1-64', '1/18': '1-18'});
  });
  test('slash wins when most use it', () {
    expect(scaleFixes(['1/64', '1/43', '1-64']), {'1-64': '1/64'});
  });
}
