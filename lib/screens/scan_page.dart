// "Do I have it?" screen.
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../filters.dart';
import '../models.dart';
import '../scan.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_photo.dart';

class ScanPage extends StatefulWidget {
  final ImageSource source;
  const ScanPage({super.key, required this.source});

  /// Asks camera or gallery, then opens the scan page.
  static Future<void> start(BuildContext context, Store st) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('DO I HAVE IT?', style: PL.heading(24)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: PL.red),
              title: const Text('Take a photo'),
              subtitle: const Text('Box with its label or SKU works best'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: PL.yellow,
              ),
              title: const Text('Choose from gallery'),
              subtitle: const Text('Screenshots from shops work too'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (src == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: ScanPage(source: src),
        ),
      ),
    );
  }

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  String? path;
  PhotoRead? read;
  List<Match> local = [];
  GeminiResult? gemini;
  String? geminiError;
  bool busy = true, asking = false, autoAsked = false;
  final q = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick(widget.source));
  }

  Future<void> _pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(
      source: src,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (!mounted) return;
    if (x == null) {
      if (path == null) Navigator.pop(context);
      return;
    }
    setState(() {
      path = x.path;
      busy = true;
      read = null;
      local = [];
      gemini = null;
      geminiError = null;
      autoAsked = false;
    });
    final st = StoreScope.of(context);
    try {
      final r = await readPhoto(x.path);
      if (!mounted) return;
      setState(() {
        read = r;
        local = localMatches(st.items, r);
        q.text = guessQuery(r);
        busy = false;
      });
      // No clear local match: ask Gemini straight away when a key is set.
      final strong = local.isNotEmpty && local.first.score >= 70;
      if (!strong && st.geminiKey.isNotEmpty) {
        autoAsked = true;
        _ask(st);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        read = const PhotoRead('', []);
        geminiError = 'Could not read the photo: $e';
      });
    }
  }

  Future<void> _ask(Store st) async {
    if (path == null) return;
    setState(() {
      asking = true;
      geminiError = null;
    });
    try {
      final g = await askGemini(st.geminiKey, path!, st.items, {
        for (final c in st.cats) c.id: c.label,
      });
      if (mounted) setState(() => gemini = g);
    } catch (e) {
      if (mounted) setState(() => geminiError = '$e');
    } finally {
      if (mounted) setState(() => asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final byId = {for (final it in st.items) it.id: it};
    final searchHits = q.text.trim().length >= 2
        ? applyAll(st, st.items, query: q.text, chip: 'all').take(20).toList()
        : <Item>[];
    final barcode = read?.barcodes.isNotEmpty == true
        ? read!.barcodes.first
        : null;
    final strong = local.isNotEmpty && local.first.score >= 70;

    Widget verdict() {
      final owned = strong || (gemini?.matches.isNotEmpty ?? false);
      final color = owned ? PL.green : PL.yellow;
      final text = busy
          ? 'Reading the photo…'
          : strong
          ? 'You have it'
          : (gemini?.matches.isNotEmpty ?? false)
          ? 'Looks like you have it'
          : asking
          ? 'Asking Gemini…'
          : local.isNotEmpty
          ? 'Possible matches'
          : 'No match found';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: .6)),
        ),
        child: Row(
          children: [
            if (busy || asking)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else
              Icon(
                owned ? Icons.check_circle : Icons.help_outline,
                color: color,
              ),
            const SizedBox(width: 10),
            Expanded(child: Text(text.toUpperCase(), style: PL.heading(22))),
          ],
        ),
      );
    }

    final siblings = [...local.map((m) => m.item)];

    return Scaffold(
      appBar: AppBar(title: const Text('DO I HAVE IT?')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (path != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(File(path!), height: 200, fit: BoxFit.cover),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('New photo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          verdict(),
          if (barcode != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Barcode read: $barcode',
                style: t.bodySmall?.copyWith(color: PL.muted),
              ),
            ),
          if (local.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('FROM THE BOX TEXT', style: PL.heading(18)),
            const SizedBox(height: 4),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final m in local)
                    _ResultRow(
                      item: m.item,
                      why: m.why,
                      siblings: siblings,
                      barcode: barcode,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (gemini != null) ...[
            Text('GEMINI', style: PL.heading(18)),
            if (gemini!.seen.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Sees: ${gemini!.seen}',
                  style: t.bodySmall?.copyWith(color: PL.muted),
                ),
              ),
            if (gemini!.matches.isEmpty)
              const Text('Gemini found nothing like it in your collection.')
            else
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (id, why) in gemini!.matches)
                      if (byId[id] != null)
                        _ResultRow(
                          item: byId[id]!,
                          why: why,
                          siblings: [
                            for (final (i, _) in gemini!.matches)
                              if (byId[i] != null) byId[i]!,
                          ],
                          barcode: barcode,
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
          ],
          if (geminiError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                geminiError!,
                style: const TextStyle(color: Color(0xFFFF6B6B)),
              ),
            ),
          if (!busy && gemini == null && !asking)
            st.geminiKey.isEmpty
                ? Text(
                    'For loose cars and unusual boxes, add a free Gemini key under More → Gemini key.',
                    style: t.bodySmall?.copyWith(color: PL.muted),
                  )
                : FilledButton.icon(
                    onPressed: () => _ask(st),
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(autoAsked ? 'Ask Gemini again' : 'Ask Gemini'),
                  ),
          if (!busy && path != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => AddFromPhoto.start(context, path: path),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text("Don't have it? Add as new model"),
            ),
          ],
          const SizedBox(height: 20),
          Text('SEARCH YOURSELF', style: PL.heading(18)),
          const SizedBox(height: 6),
          TextField(
            controller: q,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Brand, model, SKU…',
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          if (q.text.trim().length >= 2)
            searchHits.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('No models match these words.'),
                  )
                : Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final it in searchHits)
                          ItemRow(it, showSheet: true, siblings: searchHits),
                      ],
                    ),
                  ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  final Item item;
  final String why;
  final List<Item> siblings;
  final String? barcode;
  const _ResultRow({
    required this.item,
    required this.why,
    required this.siblings,
    this.barcode,
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final linked = barcode != null && norm(item.s('barcode')) == norm(barcode!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItemRow(item, showSheet: true, siblings: siblings),
        Padding(
          padding: const EdgeInsets.fromLTRB(56, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  why,
                  style: const TextStyle(fontSize: 12, color: PL.yellow),
                ),
              ),
              if (barcode != null && !linked)
                TextButton.icon(
                  onPressed: () async {
                    await st.saveBarcode(item, barcode!);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Barcode saved. Next time this box is found at once.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  label: const Text('Save barcode'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
