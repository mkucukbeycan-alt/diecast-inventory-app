import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:diecastinventory/edit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('amounts and sums like the web app', () {
    expect(parseAmt('4500').v, 4500);
    expect(parseAmt('4500').f, isNull);
    expect(parseAmt('27,5').v, 27.5);
    final a = parseAmt('27*0,71');
    expect(a.v, closeTo(19.17, 1e-9));
    expect(a.f, '=27*0.71');
    expect(parseAmt('=(12+3)*2').v, 30);
    expect(parseAmt('-150').v, -150);
    expect(parseAmt('').v, isNull);
    expect(parseAmt('abc').err, isTrue);
    expect(parseAmt('2*').err, isTrue);
    expect(amountText(19.17, '=27*0.71'), '27*0.71');
    expect(amountText(4500, ''), '4500');
  });

  test('clean drops empty values and the id', () {
    expect(clean({'id': 'x', 'a': '', 'b': null, 'c': ' v ', 'd': 0}), {
      'c': 'v',
      'd': 0,
    });
  });

  test('TCMB XML', () {
    const xml =
        '<?xml version="1.0" encoding="UTF-8"?><Tarih_Date Tarih="02.12.2026" Date="12/02/2026" Bulten_No="2026/230">'
        '<Currency CrossOrder="0" Kod="USD" CurrencyCode="USD"><Unit>1</Unit><BanknoteBuying>42.3456</BanknoteBuying></Currency>'
        '<Currency CrossOrder="9" Kod="EUR" CurrencyCode="EUR"><Unit>1</Unit><BanknoteBuying>49.0101</BanknoteBuying></Currency></Tarih_Date>';
    final r = parseRateFile('today.xml', Uint8List.fromList(utf8.encode(xml)));
    expect(r, [('2026-12-02', 42.3456, 49.0101)]);
  });

  test('EVDS xlsx', () {
    final r = parseRateFile(
      'evds.xlsx',
      File('test/fixtures/evds.xlsx').readAsBytesSync(),
    );
    expect(r, [('2026-12-01', 42.1234, 48.9876), ('2026-12-02', 42.2, 49.1)]);
  });
}
