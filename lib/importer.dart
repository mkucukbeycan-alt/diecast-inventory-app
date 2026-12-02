// Import of the web app's data: a .zip with data.json and
// images/<assetId>.jpg. Records are saved first so the app is usable at once;
// photos then upload one by one with retries. The import can be run again at
// any time: photos already uploaded are skipped, so it resumes where it stopped.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_storage/firebase_storage.dart';

import 'store.dart';

class ImportProgress {
  final String step;
  final int done;
  final int total;
  const ImportProgress(this.step, this.done, this.total);
}

class ImportSummary {
  int items = 0,
      wish = 0,
      rates = 0,
      photos = 0,
      skippedPhotos = 0,
      missingPhotos = 0,
      failedPhotos = 0;
}

Archive openZip({String? path, Uint8List? bytes}) {
  if (path != null) return ZipDecoder().decodeStream(InputFileStream(path));
  return ZipDecoder().decodeBytes(bytes!);
}

Future<T> _retry<T>(Future<T> Function() f, {int tries = 4}) async {
  var wait = const Duration(seconds: 2);
  for (var i = 1; ; i++) {
    try {
      return await f().timeout(const Duration(seconds: 90));
    } catch (e) {
      if (i >= tries) rethrow;
      await Future.delayed(wait);
      wait *= 2;
    }
  }
}

Future<ImportSummary> importZip(
  Store st,
  Archive zip,
  void Function(ImportProgress) onProgress,
) async {
  final dataFile = zip.findFile('data.json');
  if (dataFile == null) {
    throw const FormatException('data.json is missing from the file.');
  }
  final data =
      jsonDecode(utf8.decode(dataFile.readBytes()!)) as Map<String, dynamic>;
  final items = (data['items'] as List).cast<Map<String, dynamic>>();
  final wish = ((data['wish'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
  final sum = ImportSummary();

  // Photos uploaded in earlier runs: assetId -> download URL.
  final photoRef = st.metaRef('photoUrls');
  final prev = (await _retry(() => photoRef.get())).data() ?? const {};
  final urls = <String, String>{
    for (final e in prev.entries) e.key: '${e.value}',
  };

  Map<String, dynamic> withUrls(Map<String, dynamic> m) {
    final o = Map<String, dynamic>.from(m)..remove('id');
    final img = '${m['img'] ?? ''}', th = '${m['thumb'] ?? ''}';
    if (urls[img] != null) o['imgUrl'] = urls[img];
    if (urls[th] != null) o['thumbUrl'] = urls[th];
    return o;
  }

  // 1. Records first, in batches (Firestore allows 500 writes per batch).
  Future<void> writeAll(
    CollectionReference<Map<String, dynamic>> col,
    List<Map<String, dynamic>> rows,
    String step,
  ) async {
    for (var i = 0; i < rows.length; i += 200) {
      onProgress(ImportProgress(step, i, rows.length));
      await _retry(() {
        final b = st.db.batch();
        for (final r in rows.skip(i).take(200)) {
          b.set(col.doc('${r['id']}'), withUrls(r));
        }
        return b.commit();
      });
    }
  }

  await writeAll(st.itemsRef, items, 'Saving models');
  sum.items = items.length;
  await writeAll(st.wishRef, wish, 'Saving wish list');
  sum.wish = wish.length;

  onProgress(const ImportProgress('Saving rates and settings', 0, 1));
  // Firestore can't store arrays inside arrays, so each [date, usd, eur]
  // rate row is saved as {d, u, e}.
  final kur = data['kur'] as Map<String, dynamic>?;
  if (kur != null) {
    final rows = [
      for (final r in (kur['rows'] as List?) ?? const [])
        if (r is List && r.length >= 3)
          {'d': '${r[0]}', 'u': r[1], 'e': r[2]}
        else if (r is Map)
          Map<String, dynamic>.from(r),
    ];
    await _retry(() => st.metaRef('kur').set({'rows': rows}));
    sum.rates = rows.length;
  }
  // Settings are merged, so values only the phone has (the Gemini key) survive.
  final set = data['settings'];
  if (set is Map<String, dynamic>) {
    await _retry(
      () => st.metaRef('settings').set(set, SetOptions(merge: true)),
    );
  }
  final cats = data['cats'];
  if (cats is Map<String, dynamic>) {
    await _retry(() => st.metaRef('cats').set(cats));
  }

  // 2. Photos: each asset once (duplicate SKUs share pictures), skipping
  // those already uploaded. Records are updated every 20 photos, so the app
  // shows pictures as they arrive and a stop loses almost nothing.
  final users =
      <
        String,
        List<(CollectionReference<Map<String, dynamic>>, String, String)>
      >{};
  void use(
    CollectionReference<Map<String, dynamic>> col,
    Map<String, dynamic> r,
  ) {
    for (final (k, f) in [('img', 'imgUrl'), ('thumb', 'thumbUrl')]) {
      final v = '${r[k] ?? ''}';
      if (v.isNotEmpty) {
        users.putIfAbsent(v, () => []).add((col, '${r['id']}', f));
      }
    }
  }

  for (final r in items) {
    use(st.itemsRef, r);
  }
  for (final r in wish) {
    use(st.wishRef, r);
  }

  final todo = users.keys.where((id) => !urls.containsKey(id)).toList();
  sum.skippedPhotos = users.length - todo.length;
  final storage = FirebaseStorage.instance.ref('users/${st.uid}/images');
  final pending = <String>[];

  Future<void> flush() async {
    if (pending.isEmpty) return;
    final b = st.db.batch();
    for (final id in pending) {
      for (final (col, doc, field) in users[id]!) {
        b.set(col.doc(doc), {field: urls[id]}, SetOptions(merge: true));
      }
    }
    b.set(photoRef, {
      for (final id in pending) id: urls[id],
    }, SetOptions(merge: true));
    await _retry(() => b.commit());
    pending.clear();
  }

  for (var n = 0; n < todo.length; n++) {
    final id = todo[n];
    onProgress(ImportProgress('Uploading photos', n, todo.length));
    final f = zip.findFile('images/$id.jpg');
    if (f == null) {
      sum.missingPhotos++;
      continue;
    }
    try {
      final bytes = f.readBytes()!;
      final ref = storage.child('$id.jpg');
      await _retry(
        () => ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg')),
      );
      urls[id] = await _retry(() => ref.getDownloadURL());
      pending.add(id);
      sum.photos++;
    } catch (_) {
      sum.failedPhotos++;
    }
    if (pending.length >= 20) await flush();
  }
  await flush();

  await st.root.set({
    'importedAt': FieldValue.serverTimestamp(),
    'importVersion': data['version'] ?? 1,
  }, SetOptions(merge: true));
  return sum;
}
