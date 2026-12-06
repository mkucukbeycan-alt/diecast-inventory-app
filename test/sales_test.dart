import 'package:diecastinventory/models.dart';
import 'package:diecastinventory/money.dart';
import 'package:diecastinventory/sales.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rates = [
    const Rate('2026-01-01', 40, 44),
    const Rate('2026-06-01', 50, 55),
  ];
  final m = Money(
    rates,
    const Settings(faiz: .4, stopaj: .12),
    today: '2026-12-01',
  );

  test('interest stops at the sale date', () {
    final sold = Item('a', {
      'tutar': 4000,
      'pb': 'TL',
      'tarih': '2026-01-01',
      'durum': 'Satıldı',
      'satisTutar': 6000,
      'satisPb': 'TL',
      'satisTarih': '2026-07-01',
    });
    final c = m.calc(sold);
    expect(c.gun, 181);
    // Jan..Jun, compounded monthly, ending on the sale date.
    var g = 1.0;
    for (final d in [31, 28, 31, 30, 31, 30]) {
      g *= 1 + .4 * d / 365 * .88;
    }
    expect(c.mev, closeTo(4000 * (g - 1), 1e-6));
    expect(c.saleUsd, closeTo(120, 1e-9)); // 6000 TL at 50
    expect(c.min, isNull);
  });

  test('one sold row gives the same totals as the old two rows, minus late interest', () {
    final oldSold = Item('a', {
      'tutar': 4000,
      'pb': 'TL',
      'tarih': '2026-01-01',
      'durum': 'Satıldı',
    });
    final oldRec = Item('b', {
      'tutar': -6000,
      'pb': 'TL',
      'tarih': '2026-07-01',
      'durum': 'Satış Kaydı',
    });
    final merged = Item('a', {
      'tutar': 4000,
      'pb': 'TL',
      'tarih': '2026-01-01',
      'durum': 'Satıldı',
      'satisTutar': 6000,
      'satisPb': 'TL',
      'satisTarih': '2026-07-01',
    });
    final o = m.sums([oldSold, oldRec]), n = m.sums([merged]);
    expect(n.usd, closeTo(o.usd, 1e-9));
    expect(n.harc, closeTo(o.harc, 1e-9));
    expect(n.bUsd, closeTo(o.bUsd, 1e-9));
    expect(n.mev, lessThan(o.mev)); // interest no longer runs to today
    expect(n.soldFor - n.soldCost, closeTo(120 - 100, 1e-9));
  });

  test('pairs sale records with their sold model', () {
    final items = [
      Item('s1', {
        'sheet': 0,
        'sku': 'PGM-640002A',
        'durum': 'Satıldı',
        'marka': 'Porsche',
      }),
      Item('r1', {
        'sheet': 0,
        'sku': 'PGM-640002A',
        'durum': 'Satış Kaydı',
        'tutar': -8000,
        'pb': 'TL',
        'tarih': '2025-07-28',
      }),
      Item('s2', {
        'sheet': 0,
        'marka': 'Lamborghini',
        'detay': 'GT Show',
        'durum': 'Satıldı',
      }),
      Item('r2', {
        'sheet': 0,
        'marka': 'Lamborghini',
        'detay': 'GT Show',
        'durum': 'Satış Kaydı',
        'tutar': -111.99,
        'pb': 'USD',
        'tarih': '2025-07-26',
      }),
      Item('s3', {
        'sheet': 2,
        'sku': 'PRB004',
        'durum': 'Satıldı',
      }), // no record: left alone
    ];
    final got = findSaleMerges(items);
    expect(got.map((g) => '${g.sold.id}<${g.record.id}').toSet(), {
      's1<r1',
      's2<r2',
    });
    expect(got.firstWhere((g) => g.sold.id == 's1').fields, {
      'satisTutar': 8000,
      'satisPb': 'TL',
      'satisTarih': '2025-07-28',
    });
  });
}
