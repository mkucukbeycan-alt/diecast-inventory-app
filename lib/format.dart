import 'package:intl/intl.dart';

final _n0 = NumberFormat('#,##0', 'en_US');
final _n2 = NumberFormat('#,##0.00', 'en_US');

String nf(num? v, [int d = 0]) =>
    v == null || !v.isFinite ? '–' : (d == 2 ? _n2.format(v) : _n0.format(v));
String tl(num? v) => '${nf(v)} ₺';
String usd(num? v) => '\$${nf(v)}';
String usd2(num? v) => '\$${nf(v, 2)}';

/// YYYY-MM-DD -> DD.MM.YYYY
String fmtD(String s) =>
    s.length >= 10 ? '${s.substring(8, 10)}.${s.substring(5, 7)}.${s.substring(0, 4)}' : s;
