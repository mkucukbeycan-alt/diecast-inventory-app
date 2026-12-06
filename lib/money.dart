// Cost maths, the same rules as the Excel workbook and the web app.
import 'dart:convert';

import 'models.dart';

/// One exchange-rate row: date (YYYY-MM-DD), USD efektif alış, EUR efektif alış.
class Rate {
  final String date;
  final double usd;
  final double eur;
  const Rate(this.date, this.usd, this.eur);
}

class Settings {
  final double faiz; // yearly deposit interest, e.g. 0.40
  final double stopaj; // withholding tax, e.g. 0.12
  /// TCMB monthly average deposit rates, 'YYYY-MM' -> yearly rate (0.42).
  /// When present they replace [faiz]: each month earns its own rate.
  final Map<String, double> monthly;

  /// Same for USD deposits; no data means no USD interest.
  final Map<String, double> monthlyUsd;
  const Settings({
    this.faiz = .4,
    this.stopaj = .12,
    this.monthly = const {},
    this.monthlyUsd = const {},
  });

  /// Short text for the screens, e.g. "interest TCMB monthly (Oct 26 42.1%)".
  String get interestLabel {
    if (monthly.isEmpty) return 'interest ${(faiz * 100).toStringAsFixed(0)}%';
    final last = (monthly.keys.toList()..sort()).last;
    return 'interest TCMB monthly (${_mon(last)} ${(monthly[last]! * 100).toStringAsFixed(1)}%)';
  }

  static String _mon(String ym) {
    const n = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${n[int.parse(ym.substring(5, 7)) - 1]} ${ym.substring(2, 4)}';
  }

  /// Net deposit gain per 1 unit from [from] to [to], compounded monthly:
  /// at each month end the balance (with that month's interest after
  /// stopaj) rolls into the next month at the next month's rate.
  /// Months with no TCMB figure yet use the nearest month that has one;
  /// with no TCMB data at all, the fixed [faiz] is used.
  double growth(String from, String to) =>
      _growth(monthly, faiz, stopaj, from, to);

  /// Like [growth] for USD deposits.
  double growthUsd(String from, String to) =>
      _growth(monthlyUsd, 0, stopaj, from, to);

  static double _growth(
    Map<String, double> monthly,
    double faiz,
    double stopaj,
    String from,
    String to,
  ) {
    DateTime d(String s) => DateTime.utc(
      int.parse(s.substring(0, 4)),
      int.parse(s.substring(5, 7)),
      int.parse(s.substring(8, 10)),
    );
    var cur = d(from);
    final end = d(to);
    if (!end.isAfter(cur)) return 0;
    final keys = monthly.keys.toList()..sort();
    double rateFor(String ym) {
      if (monthly.isEmpty) return faiz;
      final r = monthly[ym];
      if (r != null) return r;
      // Latest month on or before ym (gaps, not-yet-published months);
      // the first month for dates before the data starts.
      var best = keys.first;
      for (final k in keys) {
        if (k.compareTo(ym) <= 0) best = k;
      }
      return monthly[best]!;
    }

    var bal = 1.0;
    while (cur.isBefore(end)) {
      final next = DateTime.utc(cur.year, cur.month + 1, 1);
      final segEnd = next.isBefore(end) ? next : end;
      final ym = '${cur.year}-${cur.month.toString().padLeft(2, '0')}';
      final days = segEnd.difference(cur).inDays;
      bal *= 1 + rateFor(ym) * days / 365 * (1 - stopaj);
      cur = segEnd;
    }
    return bal - 1;
  }
}

String todayStr([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class Cost {
  double? usd; // cost in USD at the payment-date rate
  double? harc; // spent TL
  int? gun; // days since payment
  double? mev; // deposit interest TL foregone
  double? mevUsd; // USD deposit interest foregone, in USD
  double? bUsd; // today value, USD based, in TL
  double? bTl; // today value, TL based (spent + interest)
  double? bTlUsd; // TL-based value converted to USD
  double? min; // minimum asking price TL
  // Sold models: the sale, converted at the sale-date rate.
  double? saleUsd;
  double? saleTl;
}

class Money {
  final List<Rate> rates; // sorted by date ascending
  final Settings settings;
  final String today;
  Money(this.rates, this.settings, {String? today})
    : today = today ?? todayStr();

  /// Latest rate on or before [d]; the first rate if [d] is earlier than all.
  Rate? rateAt(String d) {
    if (rates.isEmpty) return null;
    if (d.compareTo(rates.first.date) < 0) return rates.first;
    var lo = 0, hi = rates.length - 1, a = 0;
    while (lo <= hi) {
      final m = (lo + hi) >> 1;
      if (rates[m].date.compareTo(d) <= 0) {
        a = m;
        lo = m + 1;
      } else {
        hi = m - 1;
      }
    }
    return rates[a];
  }

  Rate? get current => rateAt(today);

  Cost calc(Item it) {
    final o = Cost();
    if (it.tarih.isEmpty) return o;
    final r = rateAt(it.tarih), c = current;
    if (r == null || c == null) return o;
    final t = (it.tutar ?? 0).toDouble();
    o.usd = toUsd(t, it.pb, r);
    o.harc = o.usd! * r.usd;
    // Interest runs until the sale date for sold models, else until today.
    final end = it.isSold && it.satisTarih.isNotEmpty ? it.satisTarih : today;
    var days = DateTime.parse(end).difference(DateTime.parse(it.tarih)).inDays;
    if (days < 0) days = 0;
    if (it.isSold && it.satisTutar != null && it.satisTarih.isNotEmpty) {
      final sr = rateAt(it.satisTarih)!;
      o.saleUsd = toUsd(it.satisTutar!.toDouble(), it.satisPb, sr);
      o.saleTl = o.saleUsd! * sr.usd;
    }
    o.gun = days;
    final base = o.harc! > 0 ? o.harc! : 0.0;
    o.mev = days == 0 ? 0 : base * settings.growth(it.tarih, end);
    final baseUsd = o.usd! > 0 ? o.usd! : 0.0;
    o.mevUsd = days == 0 ? 0 : baseUsd * settings.growthUsd(it.tarih, end);
    o.bUsd = o.usd! * c.usd;
    o.bTl = o.harc! + o.mev!;
    o.bTlUsd = o.bTl! / c.usd;
    o.min = t < 0 || it.isSold ? null : (o.bUsd! > o.bTl! ? o.bUsd : o.bTl);
    return o;
  }

  static double toUsd(double t, String pb, Rate r) => pb == 'TL'
      ? t / r.usd
      : pb == 'EUR'
      ? t * r.eur / r.usd
      : t;

  Totals sums(Iterable<Item> list) {
    final s = Totals();
    for (final it in list) {
      if (it.isInHand) s.n++;
      final c = calc(it);
      s.usd += c.usd ?? 0;
      s.harc += c.harc ?? 0;
      s.mev += c.mev ?? 0;
      s.mevUsd += c.mevUsd ?? 0;
      s.bUsd += c.bUsd ?? 0;
      s.bTl += c.bTl ?? 0;
      s.bTlUsd += c.bTlUsd ?? 0;
      // A sale lowers the holding cost, like the old negative sale rows.
      final cur = current;
      if (c.saleUsd != null && cur != null) {
        s.usd -= c.saleUsd!;
        s.harc -= c.saleTl!;
        s.bUsd -= c.saleUsd! * cur.usd;
        s.bTl -= c.saleTl!;
        s.bTlUsd -= c.saleTl! / cur.usd;
        s.soldCost += c.usd ?? 0;
        s.soldFor += c.saleUsd!;
      }
    }
    return s;
  }
}

class Totals {
  int n = 0;
  double usd = 0, harc = 0, mev = 0, mevUsd = 0, bUsd = 0, bTl = 0, bTlUsd = 0;
  double soldCost = 0, soldFor = 0; // USD: what sold models cost and fetched
}

class Deposit {
  final String series, usdSeries;
  final Map<String, double> months, usdMonths;
  const Deposit(this.series, this.months, this.usdSeries, this.usdMonths);
}

/// Reads data/deposit_rates.json: {"series": "TP.TRY.MT02",
/// "months": {"2025-01": 47.12, ...}, "usd": {"series": ..., "months": ...}}
/// with rates in percent. Returns 'YYYY-MM' -> yearly rate as a fraction.
Deposit? parseDeposit(String body) {
  final j = jsonDecode(body);
  if (j is! Map) return null;
  Map<String, double> read(Object? m) => {
    if (m is Map)
      for (final e in m.entries)
        if (e.value is num && RegExp(r'^\d{4}-\d{2}$').hasMatch('${e.key}'))
          '${e.key}': (e.value as num).toDouble() / 100,
  };
  final months = read(j['months']);
  final u = j['usd'] is Map ? j['usd'] as Map : const {};
  final usdMonths = read(u['months']);
  if (months.isEmpty && usdMonths.isEmpty) return null;
  return Deposit(
    '${j['series'] ?? ''}',
    months,
    '${u['series'] ?? ''}',
    usdMonths,
  );
}
