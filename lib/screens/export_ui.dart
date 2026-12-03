// More → Export to Excel and Backup.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../export.dart';
import '../models.dart';
import '../money.dart';
import '../store.dart';

class ExportUi {
  static Future<void> excel(BuildContext context, Store st) async {
    final bytes = buildWorkbook(
      items: st.items,
      wish: st.wish,
      rates: st.rates,
      settings: st.settings,
      cats: st.cats,
    );
    await _save(
      context,
      'Model_araba_envanter_${todayStr()}.xlsx',
      bytes,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Excel saved',
    );
  }

  /// Storage file name of a photo URL, used as its id in the backup.
  static String? _photoId(String url) {
    final m = RegExp(r'images%2F([^?]+?)\.jpg').firstMatch(url);
    return m?.group(1);
  }

  static Future<void> backup(BuildContext context, Store st) async {
    final withPhotos = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Backup'),
        content: const Text(
          'Saves all models, the wish list, rates and settings in one file that More → Import data can read back.\n\n'
          'Photos stay safe in your Firebase storage either way. Include copies of them too? '
          'That makes a large file and takes a few minutes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('With photos'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Data only'),
          ),
        ],
      ),
    );
    if (withPhotos == null || !context.mounted) return;

    final progress = ValueNotifier<String>('Preparing…');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: progress,
                builder: (_, v, _) => Text(v),
              ),
            ),
          ],
        ),
      ),
    );

    // Photos are referenced by id (img/thumb) so Import can upload them again.
    final images = <String, Uint8List>{};
    var failed = 0;
    List<Item> withIds(List<Item> list) => [
      for (final it in list)
        Item(it.id, {
          ...it.raw,
          if (_photoId(it.imgUrl) != null) 'img': _photoId(it.imgUrl),
          if (_photoId(it.thumbUrl) != null) 'thumb': _photoId(it.thumbUrl),
        }),
    ];
    final items = withPhotos ? withIds(st.items) : st.items;
    final wish = withPhotos ? withIds(st.wish) : st.wish;
    if (withPhotos) {
      final urls = <String, String>{};
      for (final it in [...st.items, ...st.wish]) {
        for (final u in [it.imgUrl, it.thumbUrl]) {
          final id = _photoId(u);
          if (id != null) urls[id] = u;
        }
      }
      var n = 0;
      for (final e in urls.entries) {
        progress.value = 'Photos ${++n} / ${urls.length}';
        try {
          final r = await http
              .get(Uri.parse(e.value))
              .timeout(const Duration(seconds: 60));
          if (r.statusCode == 200) {
            images[e.key] = r.bodyBytes;
          } else {
            failed++;
          }
        } catch (_) {
          failed++;
        }
      }
    }
    progress.value = 'Building the file…';
    final bytes = buildBackup(
      items: items,
      wish: wish,
      rates: st.rates,
      settings: st.settings,
      cats: st.cats,
      images: images,
    );
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await _save(
      context,
      'diecast_backup_${todayStr()}.zip',
      bytes,
      'application/zip',
      failed > 0
          ? 'Backup saved; $failed photos could not be copied'
          : 'Backup saved',
    );
  }

  static Future<void> _save(
    BuildContext context,
    String name,
    Uint8List bytes,
    String mime,
    String done,
  ) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: mime,
      );
      if (uri != null && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(done)));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save the file ($e).')),
        );
      }
    }
  }
}
