import 'package:diecastinventory/models.dart';
import 'package:diecastinventory/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rates = [
    const Rate('2026-01-01', 40, 44),
    const Rate('2026-06-01', 42, 46),
    const Rate('2026-12-01', 43, 50),
  ];
  final m = Money(
    rates,
    const Settings(faiz: .4, stopaj: .12),
    today: '2026-12-02',
  );

  test('rate lookup uses the latest rate on or before the date', () {
    expect(m.rateAt('2026-05-31')!.usd, 40);
    expect(m.rateAt('2026-06-01')!.usd, 42);
    expect(m.rateAt('2025-01-01')!.usd, 40); // before the first rate
    expect(m.current!.usd, 43);
  });

  test('TL purchase converts at the payment-date rate', () {
    final c = m.calc(
      Item('a', {
        'tutar': 840,
        'pb': 'TL',
        'tarih': '2026-06-10',
        'durum': 'Koleksiyon',
      }),
    );
    expect(c.usd, closeTo(20, 1e-9));
    expect(c.harc, closeTo(840, 1e-9));
    expect(c.gun, 175);
    expect(c.mev, closeTo(840 * .4 / 365 * 175 * .88, 1e-9));
    expect(c.bUsd, closeTo(20 * 43, 1e-9));
  });

  test('EUR purchase goes through the EUR/USD cross rate', () {
    final c = m.calc(
      Item('b', {'tutar': 10, 'pb': 'EUR', 'tarih': '2026-01-05'}),
    );
    expect(c.usd, closeTo(10 * 44 / 40, 1e-9));
  });

  test('sale records are negative and have no minimum price', () {
    final c = m.calc(
      Item('c', {
        'tutar': -50,
        'pb': 'USD',
        'tarih': '2026-06-01',
        'durum': 'Satış Kaydı',
      }),
    );
    expect(c.usd, -50);
    expect(c.mev, 0);
    expect(c.min, isNull);
  });

  test('totals count only models in hand', () {
    final s = m.sums([
      Item('a', {
        'tutar': 10,
        'pb': 'USD',
        'tarih': '2026-06-01',
        'durum': 'Koleksiyon',
      }),
      Item('b', {
        'tutar': 10,
        'pb': 'USD',
        'tarih': '2026-06-01',
        'durum': 'Satıldı',
      }),
    ]);
    expect(s.n, 1);
    expect(s.usd, 20);
  });
}
