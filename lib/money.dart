// Cost maths, the same rules as the Excel workbook and the web app.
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
  const Settings({this.faiz = .4, this.stopaj = .12});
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
    o.mev = base * settings.faiz / 365 * days * (1 - settings.stopaj);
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
  double usd = 0, harc = 0, mev = 0, bUsd = 0, bTl = 0, bTlUsd = 0;
  double soldCost = 0, soldFor = 0; // USD: what sold models cost and fetched
}
