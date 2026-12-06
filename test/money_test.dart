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
    // Compounded at each month end: Jun 10 -> Dec 2.
    var g = 1.0;
    for (final d in [21, 31, 31, 30, 31, 30, 1]) {
      g *= 1 + .4 * d / 365 * .88;
    }
    expect(c.mev, closeTo(840 * (g - 1), 1e-9));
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

  test('monthly TCMB rates: each month earns its own rate', () {
    final mm = Money(
      rates,
      const Settings(stopaj: .1, monthly: {'2026-01': .365, '2026-02': .73}),
      today: '2026-03-11',
    );
    final c = mm.calc(
      Item('m', {'tutar': 1000, 'pb': 'TL', 'tarih': '2026-01-22'}),
    );
    // 10 days of Jan at 36.5%, 28 of Feb at 73%, 10 of Mar at Feb's rate.
    final f =
        (1 + 10 * .365 / 365 * .9) *
            (1 + 28 * .73 / 365 * .9) *
            (1 + 10 * .73 / 365 * .9) -
        1;
    expect(c.gun, 48);
    expect(c.mev, closeTo(1000 * f, 1e-9));
  });

  test('months before the data use the first month', () {
    const s = Settings(monthly: {'2026-02': .365});
    expect(s.growth('2026-01-01', '2026-01-11'), closeTo(.01 * .88, 1e-12));
    expect(s.growth('2026-01-11', '2026-01-11'), 0);
  });

  test('deposit file parses percent to fractions', () {
    final p = parseDeposit(
      '{"series":"TP.TRY.MT02","months":{"2026-01":40.5,"bad":1,"2026-02":"x"},'
      '"usd":{"series":"U","months":{"2026-01":1.5}}}',
    )!;
    expect(p.series, 'TP.TRY.MT02');
    expect(p.months, {'2026-01': .405});
    expect(p.usdSeries, 'U');
    expect(p.usdMonths, {'2026-01': .015});
    expect(parseDeposit('{"months":{}}'), isNull);
  });

  test('USD deposit interest runs on the USD cost', () {
    final mm = Money(
      rates,
      const Settings(stopaj: .2, monthlyUsd: {'2026-06': .0365}),
      today: '2026-06-20',
    );
    final c = mm.calc(
      Item('u', {'tutar': 100, 'pb': 'USD', 'tarih': '2026-06-10'}),
    );
    expect(c.mevUsd, closeTo(100 * .0365 * 10 / 365 * .8, 1e-9));
    // No USD data: no USD interest.
    expect(
      m
          .calc(Item('v', {'tutar': 100, 'pb': 'USD', 'tarih': '2026-06-10'}))
          .mevUsd,
      0,
    );
  });
}
