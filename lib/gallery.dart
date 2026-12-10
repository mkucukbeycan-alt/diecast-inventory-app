// Shared photo Gallery (separate from each model's own photo).
//
// Firestore, under users/{uid}:
//   gallery/{photoId}  url, thumbUrl, ratio (w/h), bytes, added (ms),
//                      caption, albums [albumId], models [itemId],
//                      modelOf (itemId when it is a model's own photo)
//   albums/{albumId}   name, models [itemId], cover (photoId, '' = random),
//                      created, updated (ms), ord
//   meta/gallery       cols (1-3), order ('recent' | 'name' | 'own')
//
// A photo is stored once; albums only list it. A model's own photo added to
// the Gallery reuses the model's file, and the Gallery never deletes it.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'photos.dart';
import 'store.dart';

List<String> _strs(Object? x) => [
  if (x is List)
    for (final v in x)
      if ('$v'.isNotEmpty) '$v',
];

int _int(Object? x) => x is num ? x.toInt() : int.tryParse('$x') ?? 0;

class GPhoto {
  final String id;
  final Map<String, dynamic> raw;
  GPhoto(this.id, this.raw);

  String get url => '${raw['url'] ?? ''}';
  String get thumbUrl {
    final t = '${raw['thumbUrl'] ?? ''}';
    return t.isEmpty ? url : t;
  }

  String get caption => '${raw['caption'] ?? ''}'.trim();
  List<String> get albums => _strs(raw['albums']);
  List<String> get models => _strs(raw['models']);
  int get added => _int(raw['added']);

  /// When the photo was taken (from the camera's EXIF data), 0 if unknown.
  int get taken => _int(raw['taken']);

  /// Date used for sorting and month groups: taken, else added.
  int get when => taken > 0 ? taken : added;
  int get bytes => _int(raw['bytes']);
  double? get ratio => raw['ratio'] is num && (raw['ratio'] as num) > 0
      ? (raw['ratio'] as num).toDouble()
      : null;

  /// The model whose own photo this is ('' for Gallery uploads).
  String get modelOf => '${raw['modelOf'] ?? ''}';
  bool get isModelPhoto => modelOf.isNotEmpty;
  DateTime get addedAt => DateTime.fromMillisecondsSinceEpoch(added);
  DateTime get whenAt => DateTime.fromMillisecondsSinceEpoch(when);
}

class GAlbum {
  final String id;
  final Map<String, dynamic> raw;
  GAlbum(this.id, this.raw);

  String get name {
    final n = '${raw['name'] ?? ''}'.trim();
    return n.isEmpty ? 'Untitled album' : n;
  }

  List<String> get models => _strs(raw['models']);

  /// Chosen cover photo; '' means a random photo each time.
  String get cover => '${raw['cover'] ?? ''}';
  int get created => _int(raw['created']);
  int get updated => _int(raw['updated']) > 0 ? _int(raw['updated']) : created;
  num get ord => (raw['ord'] as num?) ?? created;
}

/// Upload progress shown while photos go up.
class UploadState {
  final int done, total;
  final String? error;
  const UploadState(this.done, this.total, [this.error]);
}

class Gallery {
  final Store st;
  Gallery(this.st);

  List<GPhoto> photos = []; // newest first
  List<GAlbum> albums = [];
  int cols = 3;
  String order = 'recent';
  bool loaded = false;

  /// Changes each time the Albums view opens, for random covers.
  int coverSeed = Random().nextInt(1 << 30);

  final upload = ValueNotifier<UploadState?>(null);
  final _subs = <StreamSubscription>[];

  CollectionReference<Map<String, dynamic>> get photosRef =>
      st.root.collection('gallery');
  CollectionReference<Map<String, dynamic>> get albumsRef =>
      st.root.collection('albums');
  DocumentReference<Map<String, dynamic>> get metaRef => st.metaRef('gallery');

  void start() {
    _subs.add(
      photosRef.snapshots().listen((q) {
        photos = q.docs.map((d) => GPhoto(d.id, d.data())).toList()
          ..sort((a, b) => b.when.compareTo(a.when));
        loaded = true;
        st.changed();
      }, onError: st.reportError),
    );
    _subs.add(
      albumsRef.snapshots().listen((q) {
        albums = q.docs.map((d) => GAlbum(d.id, d.data())).toList();
        st.changed();
      }, onError: st.reportError),
    );
    _subs.add(
      metaRef.snapshots().listen((d) {
        final m = d.data() ?? const {};
        cols = _int(m['cols']).clamp(1, 3);
        if (m['cols'] == null) cols = 3;
        order = '${m['order'] ?? 'recent'}';
        st.changed();
      }, onError: st.reportError),
    );
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    upload.dispose();
  }

  // ---------------- reading ----------------

  GPhoto? photo(String id) {
    for (final p in photos) {
      if (p.id == id) return p;
    }
    return null;
  }

  GAlbum? album(String id) {
    for (final a in albums) {
      if (a.id == id) return a;
    }
    return null;
  }

  List<GPhoto> photosIn(String albumId) =>
      photos.where((p) => p.albums.contains(albumId)).toList();

  /// Albums in the order chosen in Gallery settings.
  List<GAlbum> get sortedAlbums {
    final l = List.of(albums);
    switch (order) {
      case 'name':
        l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case 'own':
        l.sort((a, b) => a.ord.compareTo(b.ord));
      default:
        l.sort((a, b) => b.updated.compareTo(a.updated));
    }
    return l;
  }

  /// The chosen cover, or a random photo of the album (new per visit).
  GPhoto? coverOf(GAlbum a) {
    final list = photosIn(a.id);
    if (list.isEmpty) return null;
    if (a.cover.isNotEmpty) {
      for (final p in list) {
        if (p.id == a.cover) return p;
      }
    }
    return list[Random(coverSeed ^ a.id.hashCode).nextInt(list.length)];
  }

  /// Photos linked to the model [itemId] (photo links only).
  List<GPhoto> photosOfModel(String itemId) =>
      photos.where((p) => p.models.contains(itemId)).toList();

  List<GAlbum> albumsOfModel(String itemId) =>
      sortedAlbums.where((a) => a.models.contains(itemId)).toList();

  /// The Gallery entry made from this model's own photo, if any.
  GPhoto? modelPhotoEntry(Item it) {
    for (final p in photos) {
      if (p.modelOf == it.id && (p.url == it.imgUrl || p.url == it.thumbUrl)) {
        return p;
      }
    }
    return null;
  }

  int get bytesUsed =>
      photos.where((p) => !p.isModelPhoto).fold(0, (s, p) => s + p.bytes);

  // ---------------- writing ----------------
  // Not awaited past the local write, as elsewhere in the app.

  void _batch(
    Iterable<String> ids,
    void Function(WriteBatch b, DocumentReference<Map<String, dynamic>> ref)
    each,
  ) {
    final bs = <WriteBatch>[st.db.batch()];
    var n = 0;
    for (final id in ids) {
      if (n == 400) {
        bs.add(st.db.batch());
        n = 0;
      }
      each(bs.last, photosRef.doc(id));
      n++;
    }
    for (final b in bs) {
      b.commit().catchError(st.reportError);
    }
  }

  void _touch(Iterable<String> albumIds) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final a in albumIds) {
      albumsRef
          .doc(a)
          .set({'updated': now}, SetOptions(merge: true))
          .catchError(st.reportError);
    }
  }

  void setCols(int n) {
    cols = n;
    st.changed();
    metaRef
        .set({'cols': n}, SetOptions(merge: true))
        .catchError(st.reportError);
  }

  void setOrder(String o) {
    order = o;
    st.changed();
    metaRef
        .set({'order': o}, SetOptions(merge: true))
        .catchError(st.reportError);
  }

  /// Saves the albums' own order (used with order 'own').
  void reorderAlbums(List<GAlbum> list) {
    final b = st.db.batch();
    for (var i = 0; i < list.length; i++) {
      b.set(albumsRef.doc(list[i].id), {'ord': i}, SetOptions(merge: true));
    }
    b.commit().catchError(st.reportError);
  }

  void setCaption(String photoId, String text) => photosRef
      .doc(photoId)
      .set({
        'caption': text.replaceAll('\n', ' ').trim(),
      }, SetOptions(merge: true))
      .catchError(st.reportError);

  void addToAlbums(Iterable<String> photoIds, Iterable<String> albumIds) {
    if (albumIds.isEmpty) return;
    _batch(
      photoIds,
      (b, ref) => b.set(ref, {
        'albums': FieldValue.arrayUnion(albumIds.toList()),
      }, SetOptions(merge: true)),
    );
    _touch(albumIds);
  }

  void removeFromAlbum(Iterable<String> photoIds, String albumId) {
    final a = album(albumId);
    _batch(
      photoIds,
      (b, ref) => b.set(ref, {
        'albums': FieldValue.arrayRemove([albumId]),
      }, SetOptions(merge: true)),
    );
    // A chosen cover that leaves the album goes back to random.
    if (a != null && photoIds.contains(a.cover)) setCover(albumId, '');
  }

  void linkModels(Iterable<String> photoIds, Iterable<String> itemIds) =>
      _batch(
        photoIds,
        (b, ref) => b.set(ref, {
          'models': FieldValue.arrayUnion(itemIds.toList()),
        }, SetOptions(merge: true)),
      );

  void unlinkModel(String photoId, String itemId) => photosRef
      .doc(photoId)
      .set({
        'models': FieldValue.arrayRemove([itemId]),
      }, SetOptions(merge: true))
      .catchError(st.reportError);

  /// Deletes photos from the Gallery and every album. Files are removed
  /// from storage too, except a model's own photo (or any file a model
  /// still uses), which stays on its model page.
  void deletePhotos(Iterable<String> ids) {
    final list = [for (final id in ids) ?photo(id)];
    _batch(list.map((p) => p.id), (b, ref) => b.delete(ref));
    for (final p in list) {
      for (final a in albums.where((a) => a.cover == p.id)) {
        setCover(a.id, '');
      }
      _deleteFiles(p);
    }
  }

  String createAlbum(String name, {List<String> models = const []}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ref = albumsRef.doc();
    ref
        .set({
          'name': name.trim(),
          'models': models,
          'cover': '',
          'created': now,
          'updated': now,
          'ord': albums.length,
        })
        .catchError(st.reportError);
    return ref.id;
  }

  void renameAlbum(String id, String name) => albumsRef
      .doc(id)
      .set({'name': name.trim()}, SetOptions(merge: true))
      .catchError(st.reportError);

  void setCover(String albumId, String photoId) => albumsRef
      .doc(albumId)
      .set({'cover': photoId}, SetOptions(merge: true))
      .catchError(st.reportError);

  void setAlbumModels(String albumId, List<String> itemIds) => albumsRef
      .doc(albumId)
      .set({'models': itemIds}, SetOptions(merge: true))
      .catchError(st.reportError);

  /// Deletes the album only; its photos stay in All photos.
  void deleteAlbum(String id) {
    _batch(
      photosIn(id).map((p) => p.id),
      (b, ref) => b.set(ref, {
        'albums': FieldValue.arrayRemove([id]),
      }, SetOptions(merge: true)),
    );
    albumsRef.doc(id).delete().catchError(st.reportError);
  }

  /// Adds a model's own photo to the Gallery, reusing its file (no copy).
  String addModelPhoto(Item it) {
    final have = modelPhotoEntry(it);
    if (have != null) return have.id;
    final ref = photosRef.doc();
    ref
        .set({
          'url': it.imgUrl.isNotEmpty ? it.imgUrl : it.thumbUrl,
          'thumbUrl': it.thumbUrl.isNotEmpty ? it.thumbUrl : it.imgUrl,
          'added': DateTime.now().millisecondsSinceEpoch,
          'modelOf': it.id,
          'models': [it.id],
          'albums': <String>[],
          'caption': '',
        })
        .catchError(st.reportError);
    return ref.id;
  }

  /// Adds the own photos of [items] in one go (links, no copies). Skips
  /// models without a photo and those already in. Returns how many.
  int addModelPhotos(Iterable<Item> items) {
    final todo = [
      for (final it in items)
        if (it.hasPicture && modelPhotoEntry(it) == null) it,
    ];
    final now = DateTime.now().millisecondsSinceEpoch;
    final bs = <WriteBatch>[st.db.batch()];
    var n = 0;
    for (var i = 0; i < todo.length; i++) {
      final it = todo[i];
      if (n == 400) {
        bs.add(st.db.batch());
        n = 0;
      }
      bs.last.set(photosRef.doc(), {
        'url': it.imgUrl.isNotEmpty ? it.imgUrl : it.thumbUrl,
        'thumbUrl': it.thumbUrl.isNotEmpty ? it.thumbUrl : it.imgUrl,
        'added': now - i, // keeps the list order
        'modelOf': it.id,
        'models': [it.id],
        'albums': <String>[],
        'caption': '',
      });
      n++;
    }
    for (final b in bs) {
      b.commit().catchError(st.reportError);
    }
    return todo.length;
  }

  /// Gallery uploads that don't have a date taken yet (model photos are
  /// skipped: their files carry no camera date).
  List<GPhoto> get undated =>
      photos.where((p) => !p.isModelPhoto && p.raw['taken'] == null).toList();

  /// Reads the date taken of earlier uploads from their files. Photos
  /// without one are marked (taken: 0) so they aren't read again.
  Future<int> readDates({void Function(int done, int total)? progress}) async {
    final list = undated;
    var found = 0;
    for (var i = 0; i < list.length; i++) {
      progress?.call(i, list.length);
      int? t;
      try {
        final r = await http
            .get(Uri.parse(list[i].url))
            .timeout(const Duration(minutes: 2));
        if (r.statusCode == 200) t = await compute(_exifDateOf, r.bodyBytes);
      } catch (_) {
        continue; // try again next time
      }
      if (t != null) found++;
      photosRef
          .doc(list[i].id)
          .set({'taken': t ?? 0}, SetOptions(merge: true))
          .catchError(st.reportError);
    }
    progress?.call(list.length, list.length);
    return found;
  }

  /// Stores one picture at full resolution plus a grid thumbnail and
  /// returns the photo fields (url, thumbUrl, ratio, bytes, taken).
  Future<Map<String, dynamic>> _put(
    Uint8List bytes,
    String fileName,
    String id,
  ) async {
    final dir = FirebaseStorage.instance.ref('users/${st.uid}/images');
    final thumb = await compute(_thumb, bytes);
    final name = fileName.toLowerCase();
    final ext = name.endsWith('.png')
        ? 'png'
        : name.endsWith('.webp')
        ? 'webp'
        : name.endsWith('.heic')
        ? 'heic'
        : 'jpg';
    final type = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
    final a = dir.child('$id.$ext');
    await a
        .putData(bytes, SettableMetadata(contentType: type))
        .timeout(const Duration(minutes: 5));
    String thumbUrl = '';
    if (thumb != null) {
      final t = dir.child('${id}_t.jpg');
      await t
          .putData(thumb.$1, SettableMetadata(contentType: 'image/jpeg'))
          .timeout(const Duration(minutes: 1));
      thumbUrl = await t.getDownloadURL();
    }
    return {
      'url': await a.getDownloadURL(),
      'thumbUrl': thumbUrl,
      'ratio': ?thumb?.$2,
      'taken': ?thumb?.$3,
      'bytes': bytes.length,
    };
  }

  void _deleteFiles(GPhoto p) {
    if (p.isModelPhoto) return;
    final used = {
      for (final it in st.items) ...[it.imgUrl, it.thumbUrl],
    }..remove('');
    for (final u in {p.url, '${p.raw['thumbUrl'] ?? ''}'}) {
      if (u.isEmpty || used.contains(u)) continue;
      try {
        FirebaseStorage.instance.refFromURL(u).delete().catchError((_) {});
      } catch (_) {}
    }
  }

  /// Replaces a Gallery photo's picture with an edited one (crop/rotate).
  /// Albums, models, caption and dates stay; the old files are removed.
  Future<void> replacePicture(GPhoto p, Uint8List bytes) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final put = await _put(bytes, 'edit.jpg', 'g${stamp}_e');
    put.remove('taken'); // the edited file has no camera date; keep ours
    await photosRef.doc(p.id).set(put, SetOptions(merge: true));
    _deleteFiles(p);
  }

  /// Saves an edited copy as a separate Gallery photo with the same albums,
  /// models, caption and date; the original stays as it is.
  Future<void> addEditedCopy(GPhoto p, Uint8List bytes) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final put = await _put(bytes, 'edit.jpg', 'g${stamp}_c');
    await photosRef.doc().set({
      ...put,
      'taken': p.when,
      'added': stamp,
      'caption': p.caption,
      'albums': p.albums,
      'models': p.models,
    });
  }

  /// Edited model photo: becomes the model's own photo (same 1600 px
  /// format as model photos) and this Gallery entry shows it too. Old
  /// model files are kept, as everywhere in the app.
  Future<void> updateModelPicture(GPhoto p, Item it, String path) async {
    final (img, th) = await uploadPhoto(st.uid, path);
    await st.itemsRef.doc(it.id).set({
      'imgUrl': img,
      'thumbUrl': th,
    }, SetOptions(merge: true));
    await photosRef.doc(p.id).set({
      'url': img,
      'thumbUrl': th,
    }, SetOptions(merge: true));
  }

  /// Uploads [files] at full resolution, each with a small thumbnail for
  /// the grid. Optionally puts them straight into [albumId].
  Future<void> uploadFiles(List<XFile> files, {String? albumId}) async {
    if (files.isEmpty) return;
    var done = 0;
    String? err;
    upload.value = UploadState(0, files.length);
    for (final f in files) {
      try {
        final bytes = await f.readAsBytes();
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final put = await _put(bytes, f.name, 'g${stamp}_$done');
        await photosRef.doc().set({
          ...put,
          'added': stamp,
          'caption': '',
          'albums': [?albumId],
          'models': <String>[],
        });
      } catch (e) {
        err = 'Some photos could not be added ($e).';
      }
      done++;
      upload.value = UploadState(done, files.length, err);
    }
    if (albumId != null) _touch([albumId]);
    // Leave the finished bar up briefly, longer when something failed.
    await Future.delayed(Duration(seconds: err == null ? 2 : 8));
    upload.value = null;
  }
}

/// Grid thumbnail (longest side 640 px), the photo's width/height ratio and
/// when it was taken (ms, null if the file doesn't say). Null when the
/// picture can't be read here (it then shows the full file).
(Uint8List, double, int?)? _thumb(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) return null;
  final taken = _exifDate(src.exif);
  final o = im.bakeOrientation(src);
  final t = o.width >= o.height
      ? (o.width > 640 ? im.copyResize(o, width: 640) : o)
      : (o.height > 640 ? im.copyResize(o, height: 640) : o);
  return (im.encodeJpg(t, quality: 82), o.width / o.height, taken);
}

/// Date taken from EXIF ("2024:05:01 18:30:12"), as local time in ms.
int? _exifDate(im.ExifData? exif) {
  if (exif == null) return null;
  for (final v in [
    exif.exifIfd[0x9003], // DateTimeOriginal
    exif.exifIfd[0x9004], // DateTimeDigitized
    exif.imageIfd[0x0132], // DateTime
  ]) {
    final m = RegExp(r'(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})')
        .firstMatch(v?.toString() ?? '');
    if (m == null) continue;
    final p = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
    if (p[0] < 1990 || p[1] < 1 || p[1] > 12 || p[2] < 1) continue;
    return DateTime(p[0], p[1], p[2], p[3], p[4], p[5]).millisecondsSinceEpoch;
  }
  return null;
}

/// Date taken read from a JPEG's EXIF only (no full decode).
int? _exifDateOf(Uint8List bytes) {
  try {
    return _exifDate(im.decodeJpgExif(bytes));
  } catch (_) {
    return null;
  }
}
