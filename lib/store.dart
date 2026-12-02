// Live copy of the inventory. Firestore keeps an offline copy on the phone,
// so everything here works without signal and syncs when back online.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'money.dart';

class Store extends ChangeNotifier {
  final String uid;
  final FirebaseFirestore db;
  Store(this.uid, {FirebaseFirestore? db}) : db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get root => db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get itemsRef => root.collection('items');
  CollectionReference<Map<String, dynamic>> get wishRef => root.collection('wish');
  DocumentReference<Map<String, dynamic>> metaRef(String id) => root.collection('meta').doc(id);

  List<Item> items = [];
  List<Item> wish = [];
  List<Rate> rates = [];
  Settings settings = const Settings();
  List<Cat> cats = List.of(defaultCats);
  bool itemsLoaded = false;
  String geminiKey = '';
  Object? error;

  final _subs = <StreamSubscription>[];

  Money get money => Money(rates, settings);

  void start() {
    _subs.add(itemsRef.snapshots().listen((q) {
      items = q.docs.map((d) => Item(d.id, d.data())).toList();
      itemsLoaded = true;
      notifyListeners();
    }, onError: _onError));
    _subs.add(wishRef.snapshots().listen((q) {
      wish = q.docs.map((d) => Item(d.id, d.data())).toList();
      notifyListeners();
    }, onError: _onError));
    _subs.add(metaRef('kur').snapshots().listen((d) {
      final rows = (d.data()?['rows'] as List?) ?? const [];
      rates = [
        for (final r in rows)
          if (r is Map && r['u'] is num && r['e'] is num)
            Rate('${r['d']}', (r['u'] as num).toDouble(), (r['e'] as num).toDouble())
          else if (r is List && r.length >= 3 && r[1] is num && r[2] is num)
            Rate('${r[0]}', (r[1] as num).toDouble(), (r[2] as num).toDouble())
      ]..sort((a, b) => a.date.compareTo(b.date));
      notifyListeners();
    }, onError: _onError));
    _subs.add(metaRef('settings').snapshots().listen((d) {
      final m = d.data() ?? const {};
      geminiKey = '${m['geminiKey'] ?? ''}'.trim();
      settings = Settings(
        faiz: (m['faiz'] as num?)?.toDouble() ?? .4,
        stopaj: (m['stopaj'] as num?)?.toDouble() ?? .12,
      );
      notifyListeners();
    }, onError: _onError));
    _subs.add(metaRef('cats').snapshots().listen((d) {
      final list = (d.data()?['list'] as List?) ?? const [];
      final parsed = [
        for (final c in list)
          if (c is Map) Cat.fromMap(Map<String, dynamic>.from(c))
      ];
      cats = parsed.isEmpty ? List.of(defaultCats) : parsed;
      notifyListeners();
    }, onError: _onError));
  }

  void _onError(Object e) {
    error = e;
    notifyListeners();
  }

  Future<void> saveGeminiKey(String key) =>
      metaRef('settings').set({'geminiKey': key.trim()}, SetOptions(merge: true));

  /// Links a box barcode to a model so the next scan finds it at once.
  Future<void> saveBarcode(Item it, String code) =>
      itemsRef.doc(it.id).set({'barcode': code}, SetOptions(merge: true));

  String catLabel(int id) =>
      cats.firstWhere((c) => c.id == id, orElse: () => Cat(id, 'Sheet $id', 'Sheet $id')).label;

  int catPos(int id) {
    final i = cats.indexWhere((c) => c.id == id);
    return i < 0 ? 999 : i;
  }

  List<Item> inSheet(int id) => items.where((x) => x.sheet == id).toList();

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Makes a [Store] available to the widget tree.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
