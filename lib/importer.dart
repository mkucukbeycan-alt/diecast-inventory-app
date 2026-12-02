// One-time import of the web app's data: a .zip with data.json and
// images/<assetId>.jpg. Photos go to Firebase Storage; records to Firestore.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'store.dart';

class ImportProgress {
  final String step;
  final int done;
  final int total;
  const ImportProgress(this.step, this.done, this.total);
}

class ImportSummary {
  int items = 0, wish = 0, rates = 0, photos = 0, missingPhotos = 0;
}

Archive openZip({String? path, Uint8List? bytes}) {
  if (path != null) return ZipDecoder().decodeStream(InputFileStream(path));
  return ZipDecoder().decodeBytes(bytes!);
}

Future<ImportSummary> importZip(
  Store st,
  Archive zip,
  void Function(ImportProgress) onProgress,
) async {
  final dataFile = zip.findFile('data.json');
  if (dataFile == null) throw const FormatException('data.json is missing from the file.');
  final data = jsonDecode(utf8.decode(dataFile.readBytes()!)) as Map<String, dynamic>;
  final items = (data['items'] as List).cast<Map<String, dynamic>>();
  final wish = ((data['wish'] as List?) ?? const []).cast<Map<String, dynamic>>();
  final sum = ImportSummary();

  // 1. Photos: upload each asset once (duplicate SKUs share pictures).
  final ids = <String>{};
  for (final it in [...items, ...wish]) {
    for (final k in ['img', 'thumb']) {
      final v = '${it[k] ?? ''}';
      if (v.isNotEmpty) ids.add(v);
    }
  }
  final urls = <String, String>{};
  final storage = FirebaseStorage.instance.ref('users/${st.uid}/images');
  var n = 0;
  for (final id in ids) {
    onProgress(ImportProgress('Uploading photos', n++, ids.length));
    final f = zip.findFile('images/$id.jpg');
    if (f == null) {
      sum.missingPhotos++;
      continue;
    }
    final ref = storage.child('$id.jpg');
    await ref.putData(f.readBytes()!, SettableMetadata(contentType: 'image/jpeg'));
    urls[id] = await ref.getDownloadURL();
    sum.photos++;
  }

  Map<String, dynamic> withUrls(Map<String, dynamic> m) {
    final o = Map<String, dynamic>.from(m)..remove('id');
    final img = '${m['img'] ?? ''}', th = '${m['thumb'] ?? ''}';
    if (urls[img] != null) o['imgUrl'] = urls[img];
    if (urls[th] != null) o['thumbUrl'] = urls[th];
    return o;
  }

  // 2. Records, in batches (Firestore allows 500 writes per batch).
  Future<void> writeAll(CollectionReference<Map<String, dynamic>> col, List<Map<String, dynamic>> rows, String step) async {
    for (var i = 0; i < rows.length; i += 400) {
      onProgress(ImportProgress(step, i, rows.length));
      final b = st.db.batch();
      for (final r in rows.skip(i).take(400)) {
        b.set(col.doc('${r['id']}'), withUrls(r));
      }
      await b.commit();
    }
  }

  await writeAll(st.itemsRef, items, 'Saving models');
  sum.items = items.length;
  await writeAll(st.wishRef, wish, 'Saving wish list');
  sum.wish = wish.length;

  // 3. Rates, settings, categories.
  onProgress(const ImportProgress('Saving rates and settings', 0, 1));
  final kur = data['kur'] as Map<String, dynamic>?;
  if (kur != null) {
    await st.metaRef('kur').set(kur);
    sum.rates = ((kur['rows'] as List?) ?? const []).length;
  }
  for (final k in ['settings', 'cats']) {
    final v = data[k];
    if (v is Map<String, dynamic>) await st.metaRef(k).set(v);
  }
  await st.root.set({'importedAt': FieldValue.serverTimestamp(), 'importVersion': data['version'] ?? 1},
      SetOptions(merge: true));
  return sum;
}
