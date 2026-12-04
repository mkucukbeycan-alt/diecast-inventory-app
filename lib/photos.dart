// Model photos: a 1600 px picture and a 240 px thumbnail, as in the web app,
// uploaded to Firebase Storage under the user's folder.
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as im;

import 'local_files.dart';

(Uint8List, Uint8List) _resize(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  final o = im.bakeOrientation(src);
  im.Image fit(int max) {
    if (o.width <= max && o.height <= max) return o;
    return o.width >= o.height
        ? im.copyResize(o, width: max)
        : im.copyResize(o, height: max);
  }

  return (
    im.encodeJpg(fit(1600), quality: 85),
    im.encodeJpg(fit(240), quality: 80),
  );
}

/// Uploads the photo at [path] and returns (picture URL, thumbnail URL).
Future<(String, String)> uploadPhoto(String uid, String path) async {
  final (big, small) = await compute(_resize, await readLocal(path));
  final id = 'p${DateTime.now().millisecondsSinceEpoch}';
  final dir = FirebaseStorage.instance.ref('users/$uid/images');
  final meta = SettableMetadata(contentType: 'image/jpeg');
  final a = dir.child('$id.jpg'), b = dir.child('${id}_t.jpg');
  await a.putData(big, meta).timeout(const Duration(minutes: 2));
  await b.putData(small, meta).timeout(const Duration(minutes: 1));
  return (await a.getDownloadURL(), await b.getDownloadURL());
}
