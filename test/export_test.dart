import 'dart:io';

import 'package:archive/archive.dart';
import 'package:diecastinventory/export.dart';
import 'package:diecastinventory/models.dart';
import 'package:diecastinventory/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rates = [
    const Rate('2026-01-02', 30, 33),
    const Rate('2026-06-01', 40, 46),
  ];
  final items = [
    Item('a', {
      'sheet': 0,
      'no': 1,
      'ord': 5,
      'marka': 'Nissan',
      'model': 'GT-R',
      'tutar': 600,
      'pb': 'TL',
      'tarih': '2026-01-10',
      'durum': 'Koleksiyon',
      'note': 'gift',
    }),
    Item('b', {
      'sheet': 0,
      'no': 2,
      'ord': 6,
      'marka': 'Porsche',
      'tutar': 19.17,
      'tutarF': '=27*0.71',
      'pb': 'USD',
      'tarih': '2026-06-05',
      'durum': 'Satıldı',
      'satisTutar': 1200,
      'satisPb': 'TL',
      'satisTarih': '2026-06-20',
    }),
    Item('c', {
      'sheet': 1,
      'no': 1,
      'ord': 5,
      'marka': 'Ferrari',
      'tutar': 20,
      'pb': 'EUR',
      'tarih': '2026-03-01',
      'durum': 'Yolda',
    }),
    Item('d', {
      'sheet': 1,
      'no': 2,
      'ord': 6,
      'marka': 'Ferrari',
      'tutar': -1000,
      'pb': 'TL',
      'tarih': '2026-06-02',
      'durum': 'Satış Kaydı',
    }),
  ];
  const cats = [Cat(0, 'PGM 1/64', 'PGM 1-64'), Cat(1, 'Other', 'Diger')];

  test('workbook has the tracker sheets and formulas', () {
    final bytes = buildWorkbook(
      items: items,
      wish: const [],
      rates: rates,
      settings: const Settings(),
      cats: cats,
      today: '2026-07-01',
    );
    final z = ZipDecoder().decodeBytes(bytes);
    final wb = String.fromCharCodes(
      z.findFile('xl/workbook.xml')!.readBytes()!,
    );
    expect(wb, contains('PGM 1-64'));
    final s1 = String.fromCharCodes(
      z.findFile('xl/worksheets/sheet2.xml')!.readBytes()!,
    );
    expect(s1, contains('<f>27*0.71</f>'));
    expect(s1, contains('VLOOKUP(M5,Kur!\$A:\$I,6,TRUE)'));
    final out = Platform.environment['XLSX_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('backup holds data.json', () {
    final b = buildBackup(
      items: items,
      wish: const [],
      rates: rates,
      settings: const Settings(),
      cats: cats,
    );
    final z = ZipDecoder().decodeBytes(b);
    expect(z.findFile('data.json'), isNotNull);
  });
}
