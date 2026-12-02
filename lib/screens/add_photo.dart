// "Add from photo": take or choose a picture, let Gemini (or the on-phone
// text reader) fill in what it can, then open the new-model form.
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../scan.dart';
import '../store.dart';
import 'editor.dart';

class AddFromPhoto {
  /// [path]: a photo already taken (from "Do I have it?"); otherwise asks.
  static Future<void> start(
    BuildContext context, {
    String? path,
    ImageSource? source,
  }) async {
    final st = StoreScope.of(context);
    if (path == null) {
      final src =
          source ??
          await showModalBottomSheet<ImageSource>(
            context: context,
            showDragHandle: true,
            builder: (c) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: const Text('Take a photo'),
                    onTap: () => Navigator.pop(c, ImageSource.camera),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Choose from gallery'),
                    onTap: () => Navigator.pop(c, ImageSource.gallery),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
      if (src == null) return;
      final f = await ImagePicker().pickImage(
        source: src,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 90,
      );
      if (f == null) return;
      path = f.path;
    }
    if (!context.mounted) return;

    final values = <String, dynamic>{};
    String? note;
    // Progress dialog while reading.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(width: 16),
            Expanded(child: Text('Reading the photo…')),
          ],
        ),
      ),
    );
    try {
      if (st.geminiKey.isNotEmpty) {
        List<String> used(String k) {
          final n = <String, int>{};
          for (final it in st.items) {
            final v = it.s(k);
            if (v.isNotEmpty) n[v] = (n[v] ?? 0) + 1;
          }
          return n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
        }

        final got = await geminiReadFields(
          st.geminiKey,
          path,
          {
            for (final k in ['uretici', 'olcek', 'malzeme', 'seri', 'renk'])
              k: used(k),
          },
          [for (final c in st.cats) c.label],
        );
        final cat = got.remove('kategori');
        final hit = st.cats.where(
          (c) => c.label.toLowerCase() == (cat ?? '').toLowerCase(),
        );
        if (hit.isNotEmpty) values['sheet'] = hit.first.id;
        values.addAll(got);
      } else {
        // No Gemini key: use the on-phone reader for the item code only.
        final r = await readPhoto(path);
        final m = RegExp(r'\b([A-Z]{2,6}-?\s?\d{3,6}[A-Z]?)\b')
            .firstMatch(r.text.toUpperCase());
        if (m != null) values['sku'] = m[1]!.replaceAll(' ', '');
        if (r.barcodes.isNotEmpty) values['barcode'] = r.barcodes.first;
      }
    } catch (e) {
      note = 'Could not read the photo ($e). Fill in the form yourself.';
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // close progress
    if (note != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
    }
    await EditorPage.addNew(
      context,
      sheet: values['sheet'] as int?,
      values: values,
      photoPath: path,
    );
  }
}
