import 'package:diecastinventory/screens/rates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TCMB daily file address', () {
    expect(
      RateActions.tcmbUrl('2026-12-04').toString(),
      'https://www.tcmb.gov.tr/kurlar/202612/04122026.xml',
    );
  });

  test('weekdays after the latest rate', () {
    // 2026-12-04 is a Friday; the latest saved rate is Thursday 2026-11-26.
    expect(RateActions.missingDays('2026-11-26', '2026-12-04'), [
      '2026-11-27',
      '2026-11-30',
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
      '2026-12-04',
    ]);
    expect(RateActions.missingDays('2026-12-04', '2026-12-04'), isEmpty);
    expect(RateActions.missingDays('2020-01-01', '2026-12-04').length, 45);
  });
}
