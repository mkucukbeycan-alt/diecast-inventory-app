// Live copy of the inventory. Firestore keeps an offline copy on the phone,
// so everything here works without signal and syncs when back online.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:material_ui/material_ui.dart';

import 'edit.dart';
import 'gallery.dart';
import 'models.dart';
import 'sales.dart';
import 'money.dart';

class Store extends ChangeNotifier {
  final String uid;
  final FirebaseFirestore db;
  Store(this.uid, {FirebaseFirestore? db})
    : db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get root =>
      db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get itemsRef =>
      root.collection('items');
  CollectionReference<Map<String, dynamic>> get wishRef =>
      root.collection('wish');
  DocumentReference<Map<String, dynamic>> metaRef(String id) =>
      root.collection('meta').doc(id);

  List<Item> items = [];
  List<Item> wish = [];
  List<Rate> rates = [];
  Settings settings = const Settings();
  Map<String, double> _monthly = const {}; // TCMB deposit rates by month
  Map<String, double> _monthlyUsd = const {};
  String depositSeries = '', depositUsdSeries = '';
  List<Cat> cats = List.of(defaultCats);
  bool itemsLoaded = false;
  String geminiKey = '';
  String ghToken = ''; // read-only GitHub token for updates (private repo)
  Object? error;

  final _subs = <StreamSubscription>[];

  Money get money => Money(rates, settings);

  /// Shared photo Gallery (see gallery.dart).
  late final Gallery gallery = Gallery(this);

  /// Tells the screens that something changed (used by [gallery]).
  void changed() => notifyListeners();

  void reportError(Object e) => _onError(e);

  void start() {
    gallery.start();
    _subs.add(
      itemsRef.snapshots().listen((q) {
        items = q.docs.map((d) => Item(d.id, d.data())).toList();
        _mergeSales();
        itemsLoaded = true;
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      wishRef.snapshots().listen((q) {
        wish = q.docs.map((d) => Item(d.id, d.data())).toList();
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('kur').snapshots().listen((d) {
        final rows = (d.data()?['rows'] as List?) ?? const [];
        rates = [
          for (final r in rows)
            if (r is Map && r['u'] is num && r['e'] is num)
              Rate(
                '${r['d']}',
                (r['u'] as num).toDouble(),
                (r['e'] as num).toDouble(),
              )
            else if (r is List && r.length >= 3 && r[1] is num && r[2] is num)
              Rate(
                '${r[0]}',
                (r[1] as num).toDouble(),
                (r[2] as num).toDouble(),
              ),
        ]..sort((a, b) => a.date.compareTo(b.date));
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('settings').snapshots().listen((d) {
        final m = d.data() ?? const {};
        geminiKey = '${m['geminiKey'] ?? ''}'.trim();
        ghToken = '${m['ghToken'] ?? ''}'.trim();
        settings = Settings(
          faiz: (m['faiz'] as num?)?.toDouble() ?? .4,
          stopaj: (m['stopaj'] as num?)?.toDouble() ?? .12,
          monthly: _monthly,
          monthlyUsd: _monthlyUsd,
        );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('deposit').snapshots().listen((d) {
        final m = d.data() ?? const {};
        Map<String, double> read(Object? x) => {
          if (x is Map)
            for (final e in x.entries)
              if (e.value is num) '${e.key}': (e.value as num).toDouble(),
        };
        depositSeries = '${m['series'] ?? ''}';
        depositUsdSeries = '${m['usdSeries'] ?? ''}';
        _monthly = read(m['months']);
        _monthlyUsd = read(m['usdMonths']);
        settings = Settings(
          faiz: settings.faiz,
          stopaj: settings.stopaj,
          monthly: _monthly,
          monthlyUsd: _monthlyUsd,
        );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('cats').snapshots().listen((d) {
        final list = (d.data()?['list'] as List?) ?? const [];
        final parsed = [
          for (final c in list)
            if (c is Map) Cat.fromMap(Map<String, dynamic>.from(c)),
        ];
        cats = parsed.isEmpty ? List.of(defaultCats) : parsed;
        notifyListeners();
      }, onError: _onError),
    );
  }

  void _onError(Object e) {
    error = e;
    notifyListeners();
  }

  Future<void> saveGhToken(String t) =>
      metaRef('settings').set({'ghToken': t.trim()}, SetOptions(merge: true));

  Future<void> saveGeminiKey(String key) =>
      metaRef('settings')
          .set({'geminiKey': key.trim()}, SetOptions(merge: true));

  /// Links a box barcode to a model so the next scan finds it at once.
  Future<void> saveBarcode(Item it, String code) =>
      itemsRef.doc(it.id).set({'barcode': code}, SetOptions(merge: true));

  // ---------------- editing ----------------
  // Writes are not awaited by the screens: Firestore applies them to the
  // offline copy at once and syncs when there is signal.

  int nextNo(int sheet) =>
      inSheet(sheet).fold<int>(
        0,
        (m, x) => (int.tryParse(x.no) ?? 0) > m ? int.parse(x.no) : m,
      ) +
      1;

  num nextOrd(int sheet) =>
      inSheet(sheet).fold<num>(4, (m, x) => x.ord > m ? x.ord : m) + 1;

  /// Saves a model and returns its id. [data] is the whole record.
  String saveItem(Map<String, dynamic> data, {String? id}) {
    final ref = id == null ? itemsRef.doc() : itemsRef.doc(id);
    ref.set(clean(data)).catchError(_onError);
    return ref.id;
  }

  /// Saves a market price check on the model, without touching other fields.
  void saveMarket(String id, Map<String, dynamic> data) => itemsRef
      .doc(id)
      .set({'piyasa': data}, SetOptions(merge: true))
      .catchError(_onError);

  final _merging = <String>{};

  /// Folds old "Satış Kaydı" rows into their sold model (see sales.dart).
  void _mergeSales() {
    final todo = findSaleMerges(items)
        .where((m) => !_merging.contains(m.record.id))
        .toList();
    if (todo.isEmpty) return;
    final b = db.batch();
    for (final m in todo) {
      _merging.add(m.record.id);
      b.set(itemsRef.doc(m.sold.id), m.fields, SetOptions(merge: true));
      b.delete(itemsRef.doc(m.record.id));
    }
    b.commit().catchError(_onError);
  }

  void deleteItem(Item it) => itemsRef.doc(it.id).delete().catchError(_onError);

  /// Marks [it] as sold with the sale on the same row.
  void sellItem(
    Item it,
    Map<String, dynamic> current, {
    required double price,
    required String pb,
    required String date,
  }) {
    itemsRef
        .doc(it.id)
        .set(
          clean({
            ...current,
            'durum': 'Satıldı',
            'satisTutar': price,
            'satisPb': pb,
            'satisTarih': date,
          }),
        )
        .catchError(_onError);
  }

  void saveRates(List<Rate> list) {
    final rows = [
      for (final r in list..sort((a, b) => a.date.compareTo(b.date)))
        {'d': r.date, 'u': r.usd, 'e': r.eur},
    ];
    metaRef('kur').set({'rows': rows}).catchError(_onError);
  }

  /// Saves TCMB monthly deposit rates ('YYYY-MM' -> yearly rate).
  /// Also updates the settings at once, so the screens don't wait for
  /// Firestore to echo the write back.
  Future<void> saveDeposit(Deposit d) {
    _monthly = d.months;
    _monthlyUsd = d.usdMonths;
    depositSeries = d.series;
    depositUsdSeries = d.usdSeries;
    settings = Settings(
      faiz: settings.faiz,
      stopaj: settings.stopaj,
      monthly: _monthly,
      monthlyUsd: _monthlyUsd,
    );
    notifyListeners();
    // Not awaited past the local write: offline, Firestore syncs later.
    metaRef('deposit')
        .set({
          'series': d.series,
          'months': d.months,
          'usdSeries': d.usdSeries,
          'usdMonths': d.usdMonths,
        })
        .catchError(_onError);
    return Future.value();
  }

  void saveSettings(double faiz, double stopaj) =>
      metaRef('settings')
          .set({'faiz': faiz, 'stopaj': stopaj}, SetOptions(merge: true))
          .catchError(_onError);

  String saveWish(Map<String, dynamic> data, {String? id}) {
    final ref = id == null ? wishRef.doc() : wishRef.doc(id);
    ref.set(clean(data)).catchError(_onError);
    return ref.id;
  }

  void deleteWish(String id) => wishRef.doc(id).delete().catchError(_onError);

  void saveCats(List<Cat> list) {
    cats = List.of(list);
    notifyListeners();
    metaRef('cats')
        .set({
          'list': [
            for (final c in list) {'id': c.id, 'label': c.label, 'xl': c.xl},
          ],
        })
        .catchError(_onError);
  }

  /// Moves every model of category [from] to the end of [to] (numbered on
  /// from there, in their old order) and drops [from] from the list.
  void mergeCats(int from, int to) {
    moveItems(inSheet(from), to);
    saveCats([
      for (final c in cats)
        if (c.id != from) c,
    ]);
  }

  /// Moves [list] to the end of category [to], numbered on from its last
  /// No, keeping their order. Models already in [to] stay as they are.
  void moveItems(List<Item> list, int to) {
    final moving = list.where((x) => x.sheet != to).toList()
      ..sort((a, b) {
        final o = a.ord.compareTo(b.ord);
        return o != 0
            ? o
            : (int.tryParse(a.no) ?? 0).compareTo(int.tryParse(b.no) ?? 0);
      });
    var no = nextNo(to);
    var ord = nextOrd(to);
    final b = <WriteBatch>[db.batch()];
    var n = 0;
    for (final it in moving) {
      if (n == 400) {
        b.add(db.batch());
        n = 0;
      }
      b.last.set(itemsRef.doc(it.id), {
        'sheet': to,
        'no': no++,
        'ord': ord++,
      }, SetOptions(merge: true));
      n++;
    }
    for (final x in b) {
      x.commit().catchError(_onError);
    }
  }

  /// Sets [field] on each model in [changes] (id -> new value).
  void setField(String field, Map<String, String> changes) {
    final b = <WriteBatch>[db.batch()];
    var n = 0;
    for (final e in changes.entries) {
      if (n == 400) {
        b.add(db.batch());
        n = 0;
      }
      b.last.set(itemsRef.doc(e.key), {
        field: e.value,
      }, SetOptions(merge: true));
      n++;
    }
    for (final x in b) {
      x.commit().catchError(_onError);
    }
  }

  String catLabel(int id) => cats
      .firstWhere(
        (c) => c.id == id,
        orElse: () => Cat(id, 'Sheet $id', 'Sheet $id'),
      )
      .label;

  int catPos(int id) {
    final i = cats.indexWhere((c) => c.id == id);
    return i < 0 ? 999 : i;
  }

  List<Item> inSheet(int id) => items.where((x) => x.sheet == id).toList();

  @override
  void dispose() {
    gallery.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Makes a [Store] available to the widget tree.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
    : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
