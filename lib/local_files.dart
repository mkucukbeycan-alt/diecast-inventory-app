// Local pictures on the phone and in the browser. On the phone a picture is a
// file path; in the browser it is a blob: address. XFile reads both.
import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';

/// Bytes of a local picture.
Future<Uint8List> readLocal(String path) => XFile(path).readAsBytes();

/// Keeps [bytes] as a local picture and returns its path.
Future<String> saveLocal(Uint8List bytes, String name) async {
  if (kIsWeb) return XFile.fromData(bytes, name: name).path;
  final f = File(
    '${Directory.systemTemp.path}/${DateTime.now().millisecondsSinceEpoch}_$name',
  );
  await f.writeAsBytes(bytes);
  return f.path;
}

/// Shows a local picture.
Widget localImage(String path, {BoxFit? fit, double? height}) => kIsWeb
    ? Image.network(path, fit: fit, height: height)
    : Image.file(File(path), fit: fit, height: height);
