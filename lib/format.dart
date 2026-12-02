import 'package:intl/intl.dart';

final _fmts = <int, NumberFormat>{};

String nf(num? v, [int d = 0]) => v == null || !v.isFinite
    ? '–'
    : _fmts
          .putIfAbsent(
            d,
            () => NumberFormat('#,##0${d > 0 ? '.${'0' * d}' : ''}', 'en_US'),
          )
          .format(v);
String tl(num? v) => '${nf(v)} ₺';
String usd(num? v) => '\$${nf(v)}';
String usd2(num? v) => '\$${nf(v, 2)}';

/// YYYY-MM-DD -> DD.MM.YYYY
String fmtD(String s) => s.length >= 10
    ? '${s.substring(8, 10)}.${s.substring(5, 7)}.${s.substring(0, 4)}'
    : s;
