// Data model. Field names and stored values stay Turkish, exactly as in the
// web app and the Excel workbook, so data and exports round-trip.

class Cat {
  final int id;
  final String label; // English tab label, e.g. "PGM 1/64"
  final String xl; // Excel sheet name, e.g. "PGM 1-64"
  const Cat(this.id, this.label, this.xl);

  factory Cat.fromMap(Map<String, dynamic> m) =>
      Cat((m['id'] as num).toInt(), '${m['label'] ?? ''}', '${m['xl'] ?? ''}');
}

const defaultCats = [
  Cat(0, 'PGM 1/64', 'PGM 1-64'),
  Cat(1, 'PGM 1/43 & 1/18', 'PGM 1-43 & 1-18'),
  Cat(2, 'MiniGT · Poprace · Tarmac', 'MiniGT-Poprace-Tarmac'),
  Cat(3, 'Other', 'Diger'),
  Cat(4, 'Helmets & figures', 'Kask_Figür_vb'),
];

const durumValues = [
  'Koleksiyon',
  'Sarp Koleksiyon',
  'Lükse Dönecek',
  'Satılacak',
  'Ön Sipariş',
  'Yolda',
  'Satıldı',
  'Satış Kaydı',
];

/// Statuses that count as "in hand".
const inHand = {'Koleksiyon', 'Sarp Koleksiyon', 'Lükse Dönecek', 'Satılacak'};

const durumLabel = {
  'Koleksiyon': 'In collection',
  'Sarp Koleksiyon': "Sarp's collection",
  'Lükse Dönecek': 'Swap to Lüks',
  'Satılacak': 'For sale',
  'Ön Sipariş': 'Pre-ordered',
  'Yolda': 'On the way',
  'Satıldı': 'Sold',
  'Satış Kaydı': 'Sale record',
};

String statusLabel(String? d) =>
    d == null || d.isEmpty ? 'No status' : (durumLabel[d] ?? d);

class Item {
  final String id;
  final Map<String, dynamic> raw;
  Item(this.id, this.raw);

  String s(String k) => '${raw[k] ?? ''}'.trim();
  int get sheet => (raw['sheet'] as num?)?.toInt() ?? 0;
  num get ord => (raw['ord'] as num?) ?? 0;
  String get no => s('no');
  String get uretici => s('uretici');
  String get sku => s('sku');
  String get seri => s('seri');
  String get marka => s('marka');
  String get model => s('model');
  String get detay => s('detay');
  String get renk => s('renk');
  String get olcek => s('olcek');
  String get malzeme => s('malzeme');
  String get pb => s('pb');
  String get tarih => s('tarih'); // YYYY-MM-DD
  String get durum => s('durum');
  String get note => s('note');
  String get tutarF => s('tutarF');
  num? get tutar =>
      raw['tutar'] is num ? raw['tutar'] as num : num.tryParse(s('tutar'));
  String get thumbUrl => s('thumbUrl');
  String get imgUrl => s('imgUrl');
  bool get hasPicture => imgUrl.isNotEmpty || thumbUrl.isNotEmpty;
  bool get isInHand => inHand.contains(durum);
  bool get isSold => durum == 'Satıldı';
  // Sale of a sold model (one row per sold model since 1.5).
  num? get satisTutar => raw['satisTutar'] is num
      ? raw['satisTutar'] as num
      : num.tryParse(s('satisTutar'));
  String get satisPb => s('satisPb').isEmpty ? 'TL' : s('satisPb');
  String get satisTarih => s('satisTarih');

  String get title => [marka, model].where((x) => x.isNotEmpty).join(' ');
  String get scaleShort => olcek.replaceAll(RegExp(r'[- ]'), '');

  /// Words used by search.
  String get searchText => [
    no,
    uretici,
    sku,
    seri,
    marka,
    model,
    detay,
    renk,
    olcek,
    malzeme,
    note,
  ].join(' ').toLowerCase();
}

/// Fields shown on the model page, with English labels.
const itemFields = [
  ['uretici', 'Maker'],
  ['sku', 'SKU'],
  ['seri', 'Series / type'],
  ['marka', 'Brand / team'],
  ['model', 'Model'],
  ['detay', 'Detail'],
  ['renk', 'Colour'],
  ['olcek', 'Scale'],
  ['malzeme', 'Material'],
];
