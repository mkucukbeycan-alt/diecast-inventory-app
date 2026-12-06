// Excel export in the tracker's own layout, with live formulas (same as the
// web app's export), and a backup file that Import data can read back.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'models.dart';
import 'money.dart';

// ---------------- minimal .xlsx writer ----------------

/// Cell styles (indexes into cellXfs below).
class _S {
  static const gen = 0,
      pct = 1,
      date = 2,
      r4 = 3,
      int0 = 4,
      n2 = 5,
      n0 = 6,
      k4 = 7,
      bold = 8;
}

class _Cell {
  final Object? v; // String or num, or null
  final String? f; // formula without '='
  final int s;
  const _Cell(this.v, {this.f, this.s = _S.gen});
}

class _Sheet {
  final String name;
  final cells = <int, Map<int, _Cell>>{}; // row (1-based) -> col (0-based)
  List<double> widths = const [];
  _Sheet(this.name);
  void put(String ref, _Cell c) {
    final m = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(ref)!;
    var col = 0;
    for (final ch in m[1]!.codeUnits) {
      col = col * 26 + ch - 64;
    }
    (cells[int.parse(m[2]!)] ??= {})[col - 1] = c;
  }

  void putRC(int row, int col, _Cell c) => (cells[row] ??= {})[col] = c;
}

String colName(int c) {
  var s = '';
  c++;
  while (c > 0) {
    final r = (c - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    c = (c - 1) ~/ 26;
  }
  return s;
}

String _x(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _sheetXml(_Sheet sh) {
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    );
  if (sh.widths.isNotEmpty) {
    b.write('<cols>');
    for (var i = 0; i < sh.widths.length; i++) {
      b.write(
        '<col min="${i + 1}" max="${i + 1}" width="${sh.widths[i]}" customWidth="1"/>',
      );
    }
    b.write('</cols>');
  }
  b.write('<sheetData>');
  final rows = sh.cells.keys.toList()..sort();
  for (final r in rows) {
    b.write('<row r="$r">');
    final cols = sh.cells[r]!.keys.toList()..sort();
    for (final c in cols) {
      final cell = sh.cells[r]![c]!;
      final ref = '${colName(c)}$r';
      final st = cell.s == 0 ? '' : ' s="${cell.s}"';
      final v = cell.v;
      if (cell.f != null) {
        final f = '<f>${_x(cell.f!)}</f>';
        if (v is num) {
          b.write('<c r="$ref"$st>$f<v>${v.isFinite ? v : 0}</v></c>');
        } else {
          b.write('<c r="$ref"$st t="str">$f<v>${_x('${v ?? ''}')}</v></c>');
        }
      } else if (v is num) {
        b.write('<c r="$ref"$st><v>${v.isFinite ? v : 0}</v></c>');
      } else if (v != null) {
        b.write(
          '<c r="$ref"$st t="inlineStr"><is><t xml:space="preserve">${_x('$v')}</t></is></c>',
        );
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

const _styles =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="3"><numFmt numFmtId="164" formatCode="dd.mm.yyyy"/>'
    '<numFmt numFmtId="165" formatCode="#,##0.0000"/><numFmt numFmtId="166" formatCode="0.0000"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
    '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="9">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="9" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="1" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

Uint8List _zipXlsx(List<_Sheet> sheets) {
  final a = Archive();
  void add(String name, String text) {
    final bytes = utf8.encode(text);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_x(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets><calcPr fullCalcOnLoad="1"/></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  add('xl/styles.xml', _styles);
  for (var i = 0; i < sheets.length; i++) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheetXml(sheets[i]));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

// ---------------- the tracker workbook ----------------

/// Excel day number of a YYYY-MM-DD date.
int _dnum(String ymd) {
  final d = DateTime.parse(ymd);
  return DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(1899, 12, 30)).inDays;
}

String _safeName(String n) {
  final s = n.replaceAll(RegExp(r'[\[\]:*?/\\]'), '-').trim();
  return s.length > 31 ? s.substring(0, 31) : (s.isEmpty ? 'Sheet' : s);
}

/// Builds the Excel workbook: Özet, one sheet per category, İstek Listesi, Kur.
Uint8List buildWorkbook({
  required List<Item> items,
  required List<Item> wish,
  required List<Rate> rates,
  required Settings settings,
  required List<Cat> cats,
  String? today,
}) {
  final m = Money(rates, settings, today: today);
  final cur = m.current;
  const t = _Cell.new;
  _Cell txt(String v, {int s = _S.gen}) => _Cell(v, s: s);
  _Cell num0(num v, int s) => _Cell(v, s: s);

  // Sheet names.
  final used = <String>{'Özet', 'Kur', 'İstek Listesi'};
  final xn = <int, String>{};
  for (final c in cats) {
    final base = _safeName(c.xl.isNotEmpty ? c.xl : c.label);
    var n = base;
    var k = 2;
    while (used.contains(n)) {
      n = '${base.length > 28 ? base.substring(0, 28) : base} ${k++}';
    }
    used.add(n);
    xn[c.id] = n;
  }
  String q(String n) => "'${n.replaceAll("'", "''")}'!";

  // Özet
  final oz = _Sheet('Özet')..widths = [30, 12, 13, 14, 14, 16, 16, 16];
  oz.put('A1', txt('Özet', s: _S.bold));
  oz.put('A3', txt('Ayarlar', s: _S.bold));
  oz.put('A4', txt('Mevduat faizi (yıllık, aylık bileşik)'));
  oz.put('B4', num0(settings.faiz, _S.pct));
  oz.put('A5', txt('Stopaj'));
  oz.put('B5', num0(settings.stopaj, _S.pct));
  oz.put('A6', txt('Güncel kur tarihi'));
  oz.put(
    'B6',
    t(cur == null ? 0 : _dnum(cur.date), f: r'Kur!$L$2', s: _S.date),
  );
  oz.put('A7', txt('Güncel USD/TL'));
  oz.put('B7', t(cur?.usd ?? 0, f: r'Kur!$L$3', s: _S.r4));
  const heads = [
    'Sayfa',
    'Elde olan adet',
    'Tutar (USD)',
    'Harcama (TL)',
    'Mevduat Kazanç (TL)',
    'Bugün USD bazlı (TL)',
    'Bugün TL bazlı (TL)',
    'Bugün TL bazlı (USD)',
  ];
  for (var j = 0; j < heads.length; j++) {
    oz.putRC(9, j, txt(heads[j], s: _S.bold));
  }
  const r0 = 10;
  for (var j = 0; j < cats.length; j++) {
    final c = cats[j], r = r0 + j, n = xn[c.id]!;
    final s = m.sums(items.where((x) => x.sheet == c.id));
    oz.put('A$r', txt(n));
    for (final (col, ref, v, st) in [
      ('B', r'$C$2', s.n, _S.int0),
      ('C', r'$P$2', s.usd, _S.n2),
      ('D', r'$R$2', s.harc, _S.n0),
      ('E', r'$T$2', s.mev, _S.n0),
      ('F', r'$U$2', s.bUsd, _S.n0),
      ('G', r'$V$2', s.bTl, _S.n0),
      ('H', r'$W$2', s.bTlUsd, _S.n2),
    ]) {
      oz.put('$col$r', t(v, f: '${q(n)}$ref', s: st));
    }
  }
  final rT = r0 + cats.length, tr = rT + 1;
  final ts = m.sums(items.where((x) => xn.containsKey(x.sheet)));
  oz.put('A$tr', txt('Toplam', s: _S.bold));
  for (final (col, v, st) in [
    ('B', ts.n, _S.int0),
    ('C', ts.usd, _S.n2),
    ('D', ts.harc, _S.n0),
    ('E', ts.mev, _S.n0),
    ('F', ts.bUsd, _S.n0),
    ('G', ts.bTl, _S.n0),
    ('H', ts.bTlUsd, _S.n2),
  ]) {
    oz.put('$col$tr', t(v, f: 'SUM($col$r0:$col${rT - 1})', s: st));
  }
  final sheets = [oz];

  // Category sheets
  const h = [
    'No',
    'Üretici',
    'SKU',
    'Seri / Tür',
    'Marka / Takım',
    'Model / Açıklama',
    'Detay',
    'Renk',
    'Ölçek',
    'Malzeme',
    'Tutar',
    'Para Birimi',
    'Tarih',
    'USD/TL',
    'EUR/TL',
    'Tutar (USD)',
    'Durum',
    'Harcama (TL)',
    'Gün',
    'Mevduat Kazanç (TL)',
    'Bugün USD bazlı (TL)',
    'Bugün TL bazlı (TL)',
    'Bugün TL bazlı (USD)',
    'Min. Satış (TL)',
    'Not',
    'Satış Tarihi',
  ];
  for (final c in cats) {
    final n = xn[c.id]!;
    final ws = _Sheet(n)
      ..widths = [
        6,
        16,
        14,
        10,
        14,
        18,
        40,
        14,
        9,
        9,
        11,
        8,
        11,
        9,
        9,
        11,
        15,
        12,
        6,
        12,
        13,
        13,
        12,
        12,
        30,
      ];
    final own = items.where((x) => x.sheet == c.id).toList()
      ..sort((a, b) => a.ord.compareTo(b.ord));
    // Sales are written as negative "Satış Kaydı" rows, as in the tracker.
    final sales = [
      for (final it in own)
        if (it.isSold && it.satisTutar != null && it.satisTarih.isNotEmpty)
          Item('${it.id}_sale', {
            for (final k in [
              'sheet',
              'uretici',
              'sku',
              'seri',
              'marka',
              'model',
              'detay',
              'renk',
              'olcek',
              'malzeme',
            ])
              k: it.raw[k],
            'tutar': -it.satisTutar!,
            'pb': it.satisPb,
            'tarih': it.satisTarih,
            'durum': 'Satış Kaydı',
          }),
    ]..sort((a, b) => a.tarih.compareTo(b.tarih));
    final list = [...own, ...sales];
    final last = list.length + 4 < 5 ? 5 : list.length + 4;
    ws.put('A1', txt(n, s: _S.bold));
    for (final (k, v) in [
      ('P', 'Tutar (USD)'),
      ('R', 'Harcama (TL)'),
      ('T', 'Mevduat Kazanç (TL)'),
      ('U', 'Bugün USD bazlı (TL)'),
      ('V', 'Bugün TL bazlı (TL)'),
      ('W', 'Bugün TL bazlı (USD)'),
    ]) {
      ws.put('${k}1', txt(v));
    }
    final s = m.sums(own); // sales already counted on the sold rows
    ws.put('B2', txt('Elde olan adet'));
    ws.put(
      'C2',
      t(
        s.n,
        f: [
          'Koleksiyon',
          'Sarp Koleksiyon',
          'Lükse Dönecek',
          'Satılacak',
        ].map((d) => 'COUNTIF(\$Q\$5:\$Q\$$last,"$d")').join('+'),
        s: _S.int0,
      ),
    );
    ws.put('M2', txt('Toplam', s: _S.bold));
    for (final (k, v, st) in [
      ('P', s.usd, _S.n2),
      ('R', s.harc, _S.n0),
      ('T', s.mev, _S.n0),
      ('U', s.bUsd, _S.n0),
      ('V', s.bTl, _S.n0),
      ('W', s.bTlUsd, _S.n2),
    ]) {
      ws.put('${k}2', t(v, f: 'SUM(\$$k\$5:\$$k\$$last)', s: st));
    }
    ws.put('M3', txt('Kur tarihi'));
    ws.put(
      'P3',
      t(cur == null ? 0 : _dnum(cur.date), f: r'Kur!$L$2', s: _S.date),
    );
    for (var j = 0; j < h.length; j++) {
      ws.putRC(4, j, txt(h[j], s: _S.bold));
    }
    for (var j = 0; j < list.length; j++) {
      final it = list[j], r = 5 + j, o = m.calc(it);
      final rate = it.tarih.isEmpty ? null : m.rateAt(it.tarih);
      final no = num.tryParse(it.no);
      if (no != null) ws.put('A$r', num0(no, _S.gen));
      for (final (k, f) in [
        ('B', 'uretici'),
        ('C', 'sku'),
        ('D', 'seri'),
        ('E', 'marka'),
        ('F', 'model'),
        ('G', 'detay'),
        ('H', 'renk'),
        ('I', 'olcek'),
        ('J', 'malzeme'),
        ('L', 'pb'),
        ('Q', 'durum'),
        ('Y', 'note'),
      ]) {
        if (it.s(f).isNotEmpty) ws.put('$k$r', txt(it.s(f)));
      }
      if (it.tutar != null) {
        ws.put(
          'K$r',
          it.tutarF.startsWith('=')
              ? t(it.tutar, f: it.tutarF.substring(1), s: _S.n2)
              : num0(it.tutar!, _S.n2),
        );
      }
      if (it.tarih.isNotEmpty) ws.put('M$r', num0(_dnum(it.tarih), _S.date));
      Object e(num? v) => v ?? '';
      ws.put(
        'N$r',
        t(
          e(rate?.usd),
          f: 'IF(M$r="","",VLOOKUP(M$r,Kur!\$A:\$I,6,TRUE))',
          s: _S.r4,
        ),
      );
      ws.put(
        'O$r',
        t(
          e(rate?.eur),
          f: 'IF(M$r="","",VLOOKUP(M$r,Kur!\$A:\$I,8,TRUE))',
          s: _S.r4,
        ),
      );
      ws.put(
        'P$r',
        t(
          e(o.usd),
          f: 'IF(M$r="","",IF(L$r="TL",K$r/N$r,IF(L$r="EUR",K$r*O$r/N$r,IF(L$r="USD",K$r,"HATA"))))',
          s: _S.n2,
        ),
      );
      ws.put('R$r', t(e(o.harc), f: 'IF(P$r="","",P$r*N$r)', s: _S.n0));
      if (it.isSold && it.satisTarih.isNotEmpty) {
        ws.put('Z$r', num0(_dnum(it.satisTarih), _S.date));
      }
      ws.put(
        'S$r',
        t(e(o.gun), f: 'IF(M$r="","",IF(Z$r="",TODAY(),Z$r)-M$r)', s: _S.int0),
      );
      ws.put(
        'T$r',
        t(
          e(o.mev),
          f: 'IF(R$r="","",MAX(R$r,0)*Özet!\$B\$4/365*S$r*(1-Özet!\$B\$5))',
          s: _S.n0,
        ),
      );
      ws.put('U$r', t(e(o.bUsd), f: 'IF(P$r="","",P$r*Kur!\$L\$3)', s: _S.n0));
      ws.put('V$r', t(e(o.bTl), f: 'IF(R$r="","",R$r+T$r)', s: _S.n0));
      ws.put(
        'W$r',
        t(e(o.bTlUsd), f: 'IF(V$r="","",V$r/Kur!\$L\$3)', s: _S.n2),
      );
      ws.put(
        'X$r',
        t(e(o.min), f: 'IF(OR(U$r="",N(K$r)<0),"",MAX(U$r,V$r))', s: _S.n0),
      );
    }
    sheets.add(ws);
  }

  // İstek Listesi
  final wl = _Sheet('İstek Listesi')..widths = [5, 16, 50, 10, 10, 12, 10, 20];
  const wh = [
    'No',
    'Sayfa',
    'Detay',
    'Seri / Tür',
    'Renk',
    'Model',
    'Fiyat (TL)',
    'Not',
  ];
  for (var j = 0; j < wh.length; j++) {
    wl.putRC(1, j, txt(wh[j], s: _S.bold));
  }
  final ws2 = [...wish]..sort((a, b) => a.ord.compareTo(b.ord));
  for (var j = 0; j < ws2.length; j++) {
    final w = ws2[j], r = j + 2;
    wl.put('A$r', num0(j + 1, _S.gen));
    wl.put(
      'B$r',
      txt(xn[w.sheet] ?? (xn.values.isEmpty ? '' : xn.values.first)),
    );
    for (final (k, f) in [
      ('C', 'detay'),
      ('D', 'seri'),
      ('E', 'renk'),
      ('F', 'model'),
      ('H', 'not'),
    ]) {
      if (w.s(f).isNotEmpty) wl.put('$k$r', txt(w.s(f)));
    }
    final p = w.raw['fiyat'];
    if (p is num) wl.put('G$r', num0(p, _S.n0));
  }
  sheets.add(wl);

  // Kur
  final k = _Sheet('Kur')..widths = [11, 9, 9, 9, 9, 12, 9, 12, 9, 9, 26, 12];
  const kh = [
    'Tarih',
    'TP DK USD A YTL',
    'TP DK USD S YTL',
    'TP DK USD C YTL',
    'TP DK EUR A YTL',
    'TP DK USD A EF YTL',
    'TP DK USD S EF YTL',
    'TP DK EUR A EF YTL',
    'TP DK EUR S EF YTL',
  ];
  for (var j = 0; j < kh.length; j++) {
    k.putRC(1, j, txt(kh[j], s: _S.bold));
  }
  for (var j = 0; j < rates.length; j++) {
    final r = rates[j];
    k.put('A${j + 2}', num0(_dnum(r.date), _S.date));
    k.put('F${j + 2}', num0(r.usd, _S.k4));
    k.put('H${j + 2}', num0(r.eur, _S.k4));
  }
  k.put('K1', txt('Güncel kur (son girilen gün)', s: _S.bold));
  k.put('K2', txt('Tarih'));
  k.put(
    'L2',
    t(
      cur == null ? 0 : _dnum(cur.date),
      f: r'VLOOKUP(TODAY(),$A:$I,1,TRUE)',
      s: _S.date,
    ),
  );
  k.put('K3', txt('USD/TL'));
  k.put('L3', t(cur?.usd ?? 0, f: r'VLOOKUP(TODAY(),$A:$I,6,TRUE)', s: _S.k4));
  k.put('K4', txt('EUR/TL'));
  k.put('L4', t(cur?.eur ?? 0, f: r'VLOOKUP(TODAY(),$A:$I,8,TRUE)', s: _S.k4));
  sheets.add(k);

  return _zipXlsx(sheets);
}

// ---------------- backup ----------------

/// A backup in the same format as the web app's export, readable by
/// More → Import data. [images] maps asset ids to JPEG bytes (optional).
Uint8List buildBackup({
  required List<Item> items,
  required List<Item> wish,
  required List<Rate> rates,
  required Settings settings,
  required List<Cat> cats,
  Map<String, Uint8List> images = const {},
}) {
  Map<String, dynamic> row(Item it) => {'id': it.id, ...it.raw};
  final data = {
    'version': 1,
    'items': [for (final it in items) row(it)],
    'wish': [for (final w in wish) row(w)],
    'kur': {
      'rows': [
        for (final r in rates) [r.date, r.usd, r.eur],
      ],
    },
    'settings': {'faiz': settings.faiz, 'stopaj': settings.stopaj},
    'cats': {
      'list': [
        for (final c in cats) {'id': c.id, 'label': c.label, 'xl': c.xl},
      ],
    },
  };
  final a = Archive();
  final json = utf8.encode(jsonEncode(data));
  a.addFile(ArchiveFile('data.json', json.length, json));
  images.forEach(
    (id, bytes) => a.addFile(
      ArchiveFile.noCompress('images/$id.jpg', bytes.length, bytes),
    ),
  );
  return Uint8List.fromList(ZipEncoder().encode(a));
}
