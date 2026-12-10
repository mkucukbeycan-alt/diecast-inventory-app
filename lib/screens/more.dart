// More: exchange rates and settings, wish list, import, Gemini key, account.
import 'gallery_sheets.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../format.dart';
import '../importer.dart';
import '../theme.dart';
import '../tidy.dart';
import '../store.dart';
import 'categories.dart';
import 'export_ui.dart';
import 'rates.dart';
import 'update_ui.dart';
import 'wish.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key});
  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  ImportProgress? progress;
  String version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((p) {
      if (mounted) setState(() => version = '${p.version} (${p.buildNumber})');
    });
  }

  Future<void> _import(Store st) async {
    if (st.items.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Import again?'),
          content: Text(
            'You already have ${st.items.length} models. Importing again updates models with the same id, '
            'keeps any others, and skips photos that are already uploaded.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Import'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (f == null) return;
    setState(() => progress = const ImportProgress('Reading file', 0, 1));
    WakelockPlus.enable().catchError((_) {});
    try {
      final zip = !kIsWeb && f.path != null
          ? openZip(path: f.path)
          : openZip(bytes: await f.xFile.readAsBytes());
      final s = await importZip(st, zip, (p) {
        if (mounted) setState(() => progress = p);
      });
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Import finished'),
          content: Text(
            '${s.items} models, ${s.wish} wish-list entries, ${s.rates} exchange rates.\n'
            '${s.photos} photos uploaded${s.skippedPhotos > 0 ? ', ${s.skippedPhotos} were already there' : ''}.'
            '${s.missingPhotos > 0 ? '\n${s.missingPhotos} photos were not in the file.' : ''}'
            '${s.failedPhotos > 0 ? '\n${s.failedPhotos} photos failed. Run Import data again with the same file to retry them.' : ''}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Import stopped'),
          content: Text(
            '$e\n\nWhat was saved so far is kept. Run Import data again with the same file '
            'and it continues where it stopped.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      WakelockPlus.disable().catchError((_) {});
      if (mounted) setState(() => progress = null);
    }
  }

  Future<void> _editKey(Store st) async {
    final c = TextEditingController(text: st.geminiKey);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Gemini key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create a free key at aistudio.google.com/apikey and paste it here. '
              'It is stored only in your own Firebase data.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              decoration: const InputDecoration(hintText: 'Paste key'),
              autocorrect: false,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v != null) await st.saveGeminiKey(v);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final user = FirebaseAuth.instance.currentUser;
    final rates = st.rates.reversed.take(5).toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('MORE', style: PL.heading(26)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Latest rates', style: t.titleMedium),
                  Text('TCMB efektif alış.', style: t.bodySmall),
                  const SizedBox(height: 6),
                  if (rates.isEmpty) const Text('No rates yet.'),
                  for (final r in rates)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(child: Text(fmtD(r.date))),
                          SizedBox(
                            width: 90,
                            child: Text(
                              '\$ ${nf(r.usd, 4)}',
                              textAlign: TextAlign.right,
                            ),
                          ),
                          SizedBox(
                            width: 90,
                            child: Text(
                              '€ ${nf(r.eur, 4)}',
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    '${st.settings.interestLabel} · stopaj ${(st.settings.stopaj * 100).toStringAsFixed(0)}%',
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (!kIsWeb)
                        FilledButton.icon(
                          onPressed: () => RateActions.fetch(context, st),
                          icon: const Icon(Icons.sync),
                          label: const Text('Update from TCMB'),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: () => RateActions.import(context, st),
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Import file'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => RateActions.add(context, st),
                        icon: const Icon(Icons.add),
                        label: const Text('Add rate'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => RateActions.settings(context, st),
                        icon: const Icon(Icons.tune),
                        label: const Text('Interest & stopaj'),
                      ),
                      TextButton(
                        onPressed: st.rates.isEmpty
                            ? null
                            : () => RateActions.deleteLast(context, st),
                        child: const Text('Delete latest'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_outlined, color: PL.blue),
              title: const Text('Categories'),
              subtitle: Text(
                '${st.cats.length} categories. Add, rename, reorder or merge',
              ),
              onTap: () => CategoriesPage.open(context),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.straighten, color: PL.yellow),
              title: const Text('Tidy scales'),
              subtitle: const Text('Write every scale as - 1/64 -'),
              onTap: () => _tidyScales(context, st),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: PL.purple,
              ),
              title: const Text('Gallery settings'),
              subtitle: const Text('Album order and storage used'),
              onTap: () => GallerySettingsPage.open(context),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.favorite_border, color: PL.red),
              title: const Text('Wish list'),
              subtitle: Text('${st.wish.length} models'),
              onTap: () => WishPage.open(context),
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.table_view_outlined,
                    color: PL.green,
                  ),
                  title: const Text('Export to Excel'),
                  subtitle: const Text(
                    'Your tracker layout with live formulas',
                  ),
                  onTap: () => ExportUi.excel(context, st),
                ),
                ListTile(
                  leading: const Icon(Icons.backup_outlined, color: PL.blue),
                  title: const Text('Backup'),
                  subtitle: const Text(
                    'One file with everything; Import data reads it back',
                  ),
                  onTap: () => ExportUi.backup(context, st),
                ),
              ],
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.upload_file),
              title: const Text('Import data'),
              subtitle: progress == null
                  ? const Text(
                      'Load the export file from the web app (.zip). Keep the app open; if it stops, run it again and it continues.',
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${progress!.step} ${progress!.total > 1 ? '${progress!.done}/${progress!.total}' : ''}',
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: progress!.total > 0
                              ? progress!.done / progress!.total
                              : null,
                        ),
                      ],
                    ),
              onTap: progress == null ? () => _import(st) : null,
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.auto_awesome, color: PL.yellow),
              title: const Text('Gemini key'),
              subtitle: Text(
                st.geminiKey.isEmpty
                    ? 'Not set. Needed for loose cars in "Do I have it?"'
                    : 'Set (…${st.geminiKey.substring(st.geminiKey.length > 4 ? st.geminiKey.length - 4 : 0)}). Tap to change.',
              ),
              onTap: () => _editKey(st),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(user?.email ?? 'Signed in'),
              subtitle: const Text('Sign out'),
              onTap: () => FirebaseAuth.instance.signOut(),
            ),
          ),
          if (st.error != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: const Text('Sync problem'),
                subtitle: Text('${st.error}'),
              ),
            ),
          if (!kIsWeb)
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.system_update_outlined),
                    title: const Text('Check for updates'),
                    subtitle: Text('This is version $version'),
                    onTap: () => UpdateUi.check(context, st),
                  ),
                  if (st.ghToken.isNotEmpty)
                    ListTile(
                      dense: true,
                      leading: const SizedBox(width: 24),
                      title: const Text('Update token'),
                      subtitle: const Text(
                        'Set. Not needed once the repository is public.',
                      ),
                      onTap: () => UpdateUi.editToken(context, st),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// Shows which scale values would change and how many models each touches,
/// and changes them only after the user confirms.
Future<void> _tidyScales(BuildContext context, Store st) async {
  final fixes = scaleFixes(st.items.map((x) => x.olcek));
  final byValue = <String, int>{};
  final changes = <String, String>{};
  for (final it in st.items) {
    final to = fixes[it.olcek];
    if (to == null) continue;
    changes[it.id] = to;
    byValue[it.olcek] = (byValue[it.olcek] ?? 0) + 1;
  }
  if (changes.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('All scales already match.')));
    return;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Tidy scales'),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final e in byValue.entries)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('"${e.key}"  →  "${fixes[e.key]}"'),
                trailing: Text(
                  '${e.value} models',
                  style: const TextStyle(color: PL.muted),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: Text('Change ${changes.length} models'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  st.setField('olcek', changes);
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text('${changes.length} models updated.')));
}
