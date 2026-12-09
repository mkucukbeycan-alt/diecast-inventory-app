import 'package:diecastinventory/components.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scale display', () {
    expect(scaleText('1-64'), '1:64');
    expect(scaleText('- 1/64 -'), '1:64');
    expect(scaleText('1/43'), '1:43');
    expect(scaleText('1/64 & 1/43'), '1/64 & 1/43');
    expect(scaleText('Mixed'), 'Mixed');
  });
}
