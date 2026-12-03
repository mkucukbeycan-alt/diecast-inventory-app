// Search, quick filters, column filters and sorting, as in the web app.
import 'models.dart';
import 'store.dart';

const filterKeys = [
  ['sheet', 'Category'],
  ['durum', 'Status'],
  ['olcek', 'Scale'],
  ['uretici', 'Maker'],
  ['marka', 'Brand / team'],
  ['model', 'Model'],
  ['seri', 'Series / type'],
  ['renk', 'Colour'],
  ['malzeme', 'Material'],
  ['pb', 'Currency'],
  ['fiyat', 'Cost (USD)'],
  ['yil', 'Year bought'],
  ['ay', 'Month bought'],
  ['skuv', 'SKU'],
  ['resim', 'Picture'],
  ['notv', 'Note'],
];

const priceBands = [
  [25, 'Under \$25'],
  [50, '\$25–50'],
  [100, '\$50–100'],
  [200, '\$100–200'],
  [1e9, 'Over \$200'],
];

const quickChips = [
  ['elde', 'In hand'],
  ['all', 'All'],
  ['satilacak', 'For sale'],
  ['sarp', 'Sarp'],
  ['onsiparis', 'Pre-ordered'],
  ['yolda', 'On the way'],
  ['sold', 'Sold'],
  ['nosku', 'No SKU'],
  ['noprice', 'No price'],
];

const sortOptions = [
  ['ord', 'Sheet order'],
  ['new', 'Date: new to old'],
  ['old', 'Date: old to new'],
  ['cheap', 'Price: low to high'],
  ['price', 'Price: high to low'],
  ['az', 'Name: A to Z'],
  ['za', 'Name: Z to A'],
  ['maker', 'Maker'],
];

/// The value of filter [k] for item [it].
String filterValue(Store st, Item it, String k) {
  switch (k) {
    case 'yil':
      return it.tarih.length >= 4 ? it.tarih.substring(0, 4) : '';
    case 'ay':
      return it.tarih.length >= 7 ? it.tarih.substring(0, 7) : '';
    case 'olcek':
      return it.scaleShort;
    case 'sheet':
      return st.catLabel(it.sheet);
    case 'durum':
      return statusLabel(it.durum);
    case 'skuv':
      return it.sku.isNotEmpty ? 'Has SKU' : 'No SKU';
    case 'resim':
      return it.hasPicture ? 'Has picture' : 'No picture';
    case 'notv':
      return it.note.isNotEmpty ? 'Has note' : 'No note';
    case 'fiyat':
      if (it.tutar == null) return 'No price';
      final u = st.money.calc(it).usd;
      if (u == null) return 'No date';
      if (u < 0) return 'Sale record';
      for (final b in priceBands) {
        if (u < (b[0] as num)) return b[1] as String;
      }
      return '';
    default:
      return it.s(k);
  }
}

int compareFilterValues(Store st, String k, String a, String b) {
  switch (k) {
    case 'fiyat':
      int pos(String x) => priceBands.indexWhere((p) => p[1] == x);
      return pos(a) - pos(b);
    case 'sheet':
      int cp(String x) => st.cats.indexWhere((c) => c.label == x);
      return cp(a) - cp(b);
    case 'durum':
      int dp(String x) => durumValues.indexWhere((d) => statusLabel(d) == x);
      return dp(a) - dp(b);
    case 'yil':
    case 'ay':
      return b.compareTo(a);
    default:
      return _natural(a, b);
  }
}

int _natural(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final ma = re.allMatches(a.toLowerCase()).toList(),
      mb = re.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < ma.length && i < mb.length; i++) {
    final x = ma[i].group(0)!, y = mb[i].group(0)!;
    final nx = int.tryParse(x), ny = int.tryParse(y);
    final c = (nx != null && ny != null) ? nx.compareTo(ny) : x.compareTo(y);
    if (c != 0) return c;
  }
  return ma.length - mb.length;
}

bool passChip(Item it, String chip) {
  switch (chip) {
    case 'all':
      return true;
    case 'elde':
      return it.isInHand;
    case 'satilacak':
      return it.durum == 'Satılacak';
    case 'sold':
      return it.durum == 'Satıldı' || it.durum == 'Satış Kaydı';
    case 'sarp':
      return it.durum == 'Sarp Koleksiyon';
    case 'onsiparis':
      return it.durum == 'Ön Sipariş';
    case 'yolda':
      return it.durum == 'Yolda';
    case 'nosku':
      return it.sku.isEmpty;
    case 'noprice':
      return it.tutar == null;
  }
  return true;
}

List<Item> applyAll(
  Store st,
  List<Item> base, {
  String query = '',
  String chip = 'elde',
  Map<String, String> filters = const {},
  String sort = 'ord',
}) {
  final q = query.trim().toLowerCase();
  final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final money = st.money;
  final l = base.where((it) {
    if (!passChip(it, chip)) return false;
    for (final e in filters.entries) {
      if (filterValue(st, it, e.key) != e.value) return false;
    }
    if (words.isNotEmpty) {
      final t = it.searchText;
      for (final w in words) {
        if (!t.contains(w)) return false;
      }
    }
    return true;
  }).toList();

  final price = <String, double?>{};
  double? pr(Item x) => price.putIfAbsent(x.id, () => money.calc(x).usd);
  String nm(Item x) => [
    x.marka,
    x.model,
    x.detay,
    x.renk,
  ].where((s) => s.isNotEmpty).join(' ').toLowerCase();
  int byOrd(Item a, Item b) {
    final c = st.catPos(a.sheet) - st.catPos(b.sheet);
    return c != 0 ? c : a.ord.compareTo(b.ord);
  }

  bool ok(double? v) => v != null && v.isFinite && v > 0;
  int np(Item a, Item b, int Function(double, double) f) {
    final x = pr(a), y = pr(b);
    if (!ok(x) && !ok(y)) return byOrd(a, b);
    if (!ok(x)) return 1;
    if (!ok(y)) return -1;
    final c = f(x!, y!);
    return c != 0 ? c : byOrd(a, b);
  }

  int Function(Item, Item) cmp;
  switch (sort) {
    case 'new':
      cmp = (a, b) {
        final c = b.tarih.compareTo(a.tarih);
        return c != 0 ? c : b.ord.compareTo(a.ord);
      };
    case 'old':
      cmp = (a, b) {
        final c = (a.tarih.isEmpty ? '9999' : a.tarih).compareTo(
          b.tarih.isEmpty ? '9999' : b.tarih,
        );
        return c != 0 ? c : a.ord.compareTo(b.ord);
      };
    case 'price':
      cmp = (a, b) => np(a, b, (x, y) => y.compareTo(x));
    case 'cheap':
      cmp = (a, b) => np(a, b, (x, y) => x.compareTo(y));
    case 'az':
      cmp = (a, b) {
        final c = nm(a).compareTo(nm(b));
        return c != 0 ? c : byOrd(a, b);
      };
    case 'za':
      cmp = (a, b) {
        final c = nm(b).compareTo(nm(a));
        return c != 0 ? c : byOrd(a, b);
      };
    case 'maker':
      cmp = (a, b) {
        var c = (a.uretici.isEmpty ? '~' : a.uretici.toLowerCase()).compareTo(
          b.uretici.isEmpty ? '~' : b.uretici.toLowerCase(),
        );
        if (c == 0) c = nm(a).compareTo(nm(b));
        return c != 0 ? c : byOrd(a, b);
      };
    default:
      cmp = byOrd;
  }
  l.sort(cmp);
  return l;
}
