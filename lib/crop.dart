// Crop a photo with the system cropper (uCrop on Android). Free-form box,
// with rotate. Back/cancel keeps the photo as it was.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import 'theme.dart';

/// The cropped file's path, or null when the person backs out.
Future<String?> cropPhoto(String path) async {
  if (kIsWeb) return null;
  try {
    final f = await ImageCropper().cropImage(
      sourcePath: path,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop photo',
          toolbarColor: PL.bg,
          toolbarWidgetColor: PL.text,
          backgroundColor: PL.bg,
          activeControlsWidgetColor: PL.red,
          statusBarLight: false,
          navBarLight: false,
          lockAspectRatio: false,
          initAspectRatio: CropAspectRatioPreset.original,
          aspectRatioPresets: const [
            CropAspectRatioPreset.original,
            CropAspectRatioPreset.square,
            CropAspectRatioPreset.ratio4x3,
            CropAspectRatioPreset.ratio16x9,
          ],
        ),
      ],
    );
    return f?.path;
  } catch (_) {
    return null;
  }
}

/// Pick a photo, then offer the cropper. Backing out of the cropper keeps
/// the whole photo; backing out of the picker returns null.
Future<String?> pickAndCrop(
  ImageSource src, {
  double max = 2000,
  int quality = 90,
}) async {
  final f = await ImagePicker().pickImage(
    source: src,
    maxWidth: max,
    maxHeight: max,
    imageQuality: quality,
  );
  if (f == null) return null;
  return await cropPhoto(f.path) ?? f.path;
}
