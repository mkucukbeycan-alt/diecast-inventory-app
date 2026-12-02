// More: exchange rates (read-only in phase 1), import, account, version.
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../format.dart';
import '../importer.dart';
import '../store.dart';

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
          content: Text('You already have ${st.items.length} models. Importing replaces models with the same id '
              'and keeps any others.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Import')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['zip']);
    if (f == null) return;
    setState(() => progress = const ImportProgress('Reading file', 0, 1));
    try {
      final zip = f.path != null ? openZip(path: f.path) : openZip(bytes: await f.xFile.readAsBytes());
      final s = await importZip(st, zip, (p) {
        if (mounted) setState(() => progress = p);
      });
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Import finished'),
          content: Text('${s.items} models, ${s.wish} wish-list entries, ${s.rates} exchange rates, '
              '${s.photos} photos.${s.missingPhotos > 0 ? '\n${s.missingPhotos} photos were not in the file.' : ''}'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    } finally {
      if (mounted) setState(() => progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final user = FirebaseAuth.instance.currentUser;
    final rates = st.rates.reversed.take(15).toList();
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Text('More', style: t.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Latest rates', style: t.titleMedium),
              Text('TCMB efektif alış. Adding and importing rates comes in the next version.',
                  style: t.bodySmall),
              const SizedBox(height: 6),
              if (rates.isEmpty) const Text('No rates yet.'),
              for (final r in rates)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text(fmtD(r.date))),
                    SizedBox(width: 90, child: Text('\$ ${nf(r.usd, 4)}', textAlign: TextAlign.right)),
                    SizedBox(width: 90, child: Text('€ ${nf(r.eur, 4)}', textAlign: TextAlign.right)),
                  ]),
                ),
              const SizedBox(height: 6),
              Text(
                  'Interest ${(st.settings.faiz * 100).toStringAsFixed(0)}% · stopaj ${(st.settings.stopaj * 100).toStringAsFixed(0)}%',
                  style: t.bodySmall),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Import data'),
            subtitle: progress == null
                ? const Text('Load the export file from the web app (.zip)')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${progress!.step} ${progress!.total > 1 ? '${progress!.done}/${progress!.total}' : ''}'),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: progress!.total > 0 ? progress!.done / progress!.total : null),
                  ]),
            onTap: progress == null ? () => _import(st) : null,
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
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Version $version', style: t.bodySmall),
        ),
      ]),
    );
  }
}
