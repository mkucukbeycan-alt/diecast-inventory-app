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
    o.usd = it.pb == 'TL'
        ? t / r.usd
        : it.pb == 'EUR'
        ? t * r.eur / r.usd
        : t;
    o.harc = o.usd! * r.usd;
    final days = DateTime.parse(today)
        .difference(DateTime.parse(it.tarih))
        .inDays;
    o.gun = days;
    final base = o.harc! > 0 ? o.harc! : 0.0;
    o.mev = base * settings.faiz / 365 * days * (1 - settings.stopaj);
    o.bUsd = o.usd! * c.usd;
    o.bTl = o.harc! + o.mev!;
    o.bTlUsd = o.bTl! / c.usd;
    o.min = t < 0 ? null : (o.bUsd! > o.bTl! ? o.bUsd : o.bTl);
    return o;
  }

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
    }
    return s;
  }
}

class Totals {
  int n = 0;
  double usd = 0, harc = 0, mev = 0, bUsd = 0, bTl = 0, bTlUsd = 0;
}
