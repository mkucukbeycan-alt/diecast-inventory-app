import 'package:diecastinventory/models.dart';
import 'package:diecastinventory/scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final items = [
    Item('a', {
      'sku': 'MGT00123',
      'uretici': 'Mini GT',
      'marka': 'Nissan',
      'model': 'GT-R R35',
      'durum': 'Koleksiyon',
    }),
    Item('b', {
      'sku': 'PGM-640101',
      'uretici': 'PGM',
      'marka': 'Porsche',
      'model': 'RWB 930',
      'durum': 'Koleksiyon',
    }),
    Item('c', {
      'sku': '',
      'uretici': 'Tarmac',
      'marka': 'Honda',
      'model': 'NSX',
      'barcode': '4897102011234',
    }),
  ];

  test('SKU printed with a space still matches', () {
    final m = localMatches(
      items,
      const PhotoRead('MINI GT\nMGT 00123\nNissan GT-R (R35)', []),
    );
    expect(m.first.item.id, 'a');
    expect(m.first.score, greaterThanOrEqualTo(100));
  });

  test('one misread character still matches the SKU', () {
    final m = localMatches(items, const PhotoRead('PGM-64O101 Porsche', []));
    expect(m.first.item.id, 'b');
  });

  test('barcode wins', () {
    final m = localMatches(items, const PhotoRead('', ['4897102011234']));
    expect(m.single.item.id, 'c');
  });

  test('unrelated text finds nothing', () {
    expect(
      localMatches(items, const PhotoRead('Hot Wheels Ferrari F40', [])),
      isEmpty,
    );
  });

  test('SKU candidates from a box underside', () {
    final c = skuCandidates(
      'Made in China 2024\nMGT 00654-L\n4897102011234\nTSM Model Ltd',
      ['MGT00123', 'PGM-640101'],
    );
    expect(c.first, 'MGT00654-L');
    expect(c, isNot(contains('4897102011234')));
  });
}
