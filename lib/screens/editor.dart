// Add or edit a model. Same fields and rules as the web app's editor:
// price can be a sum like 27*0,71 (kept as formula), the number follows the
// category, and "I sold it" stores the sale on the same row.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../net_photo.dart';
import '../crop.dart';
import '../edit.dart';
import '../format.dart';
import '../local_files.dart';
import '../models.dart';
import '../money.dart';
import '../photos.dart';
import '../scan.dart' show norm, readPhoto, skuCandidates;
import '../store.dart';
import '../theme.dart';

const currencies = ['TL', 'USD', 'EUR'];

class EditorPage extends StatefulWidget {
  /// The model to edit, or null for a new one.
  final Item? item;

  /// Starting values for a new model (field names as stored).
  final Map<String, dynamic>? prefill;

  /// A local photo to use as the picture (Add from photo).
  final String? photoPath;

  /// Wish-list entry to remove once this new model is saved.
  final String? wishId;

  const EditorPage({
    super.key,
    this.item,
    this.prefill,
    this.photoPath,
    this.wishId,
  });

  /// Opens the editor for a new model with sensible defaults for [sheet].
  static Future<void> addNew(
    BuildContext context, {
    int? sheet,
    Map<String, dynamic>? values,
    String? photoPath,
    String? wishId,
  }) {
    final st = StoreScope.of(context);
    final sh =
        sheet ??
        (values?['sheet'] as int?) ??
        (st.cats.isNotEmpty ? st.cats.first.id : 0);
    final last = [...st.inSheet(sh)]..sort((a, b) => b.ord.compareTo(a.ord));
    final base = <String, dynamic>{
      'sheet': sh,
      'no': st.nextNo(sh),
      'pb': 'TL',
      'tarih': todayStr(),
      'durum': 'Koleksiyon',
      if (last.isNotEmpty) 'olcek': last.first.olcek,
      if (last.isNotEmpty) 'malzeme': last.first.malzeme,
      if (sh < 2) 'uretici': 'PGM',
      ...?values,
    };
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: EditorPage(
            prefill: base,
            photoPath: photoPath,
            wishId: wishId,
          ),
        ),
      ),
    );
  }

  /// A new model pre-filled from [data], with the same picture (photo
  /// files are never deleted, so sharing them is safe). No barcode, sale
  /// or market check; today's date, In collection, next number.
  static Map<String, dynamic> copyFields(Map<String, dynamic> data) =>
      Map<String, dynamic>.of(data)..removeWhere(
        (k, _) => const {
          'barcode',
          'ord',
          'no',
          'tarih',
          'durum',
          'satisTutar',
          'satisPb',
          'satisTarih',
          'piyasa',
        }.contains(k),
      );

  static Future<void> duplicateOf(BuildContext context, Item it) =>
      addNew(context, values: copyFields(it.raw));

  static Future<void> edit(BuildContext context, Item it) {
    final st = StoreScope.of(context);
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: EditorPage(item: it),
        ),
      ),
    );
  }

  @override
  State<EditorPage> createState() => _EditorPageState();
}

const _textFields = [
  ['uretici', 'Maker'],
  ['sku', 'SKU'],
  ['seri', 'Series / type'],
  ['marka', 'Brand / team'],
  ['model', 'Model'],
  ['renk', 'Colour'],
  ['olcek', 'Scale'],
  ['malzeme', 'Material'],
];

class _EditorPageState extends State<EditorPage> {
  late final Map<String, dynamic> x;
  late final int origSheet;
  late final String origNo;
  final c = <String, TextEditingController>{};
  String? newPhoto; // local path waiting to upload
  bool removePhoto = false, saving = false;
  String? err;

  bool get isNew => widget.item == null;

  @override
  void initState() {
    super.initState();
    x = Map<String, dynamic>.from(
      widget.item?.raw ?? widget.prefill ?? const {},
    );
    newPhoto = widget.photoPath;
    origSheet = (x['sheet'] as num?)?.toInt() ?? 0;
    origNo = '${x['no'] ?? ''}';
    for (final k in [..._textFields.map((f) => f[0]), 'detay', 'note', 'no']) {
      c[k] = TextEditingController(
        text: '${x[k] ?? ''}'.replaceAll(RegExp(r'\.0$'), ''),
      );
    }
    c['tutar'] = TextEditingController(
      text: amountText(
        x['tutar'] is num
            ? x['tutar'] as num
            : num.tryParse('${x['tutar'] ?? ''}'),
        '${x['tutarF'] ?? ''}',
      ),
    );
    c['satisTutar'] = TextEditingController(
      text: amountText(
        x['satisTutar'] is num
            ? x['satisTutar'] as num
            : num.tryParse('${x['satisTutar'] ?? ''}'),
        '',
      ),
    );
  }

  @override
  void dispose() {
    for (final t in c.values) {
      t.dispose();
    }
    super.dispose();
  }

  int get sheet => (x['sheet'] as num?)?.toInt() ?? 0;

  /// Current form values as a record.
  Map<String, dynamic> read() {
    final o = Map<String, dynamic>.from(x);
    for (final f in _textFields) {
      o[f[0]] = c[f[0]]!.text.trim();
    }
    o['detay'] = c['detay']!.text.trim();
    o['note'] = c['note']!.text.trim();
    final n = c['no']!.text.trim();
    o['no'] = n.isEmpty ? null : (int.tryParse(n) ?? n);
    final a = parseAmt(c['tutar']!.text);
    if (!a.err) {
      o['tutar'] = a.v;
      o['tutarF'] = a.f;
    }
    if (o['durum'] == 'Satıldı') {
      final sa = parseAmt(c['satisTutar']!.text);
      if (!sa.err) o['satisTutar'] = sa.v;
      if (o['satisTutar'] != null && '${o['satisPb'] ?? ''}'.isEmpty) {
        o['satisPb'] = 'TL';
      }
    } else {
      // Not sold (any more): no sale on the record.
      o.remove('satisTutar');
      o.remove('satisPb');
      o.remove('satisTarih');
    }
    return o;
  }

  Future<void> pickPhoto(ImageSource src) async {
    final f = await pickAndCrop(src);
    if (f != null && mounted) {
      setState(() {
        newPhoto = f;
        removePhoto = false;
      });
    }
  }

  /// Read the SKU off a photo of the box (usually its underside).
  Future<void> scanSku(Store st) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Read SKU from a photo')),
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
    if (src == null || !mounted) return;
    final path = await pickAndCrop(src, max: 2400, quality: 92);
    if (path == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    List<String> found;
    try {
      final r = await readPhoto(path);
      found = skuCandidates(r.text, st.items.map((i) => i.sku));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not read it: $e')));
      return;
    }
    if (!mounted) return;
    if (found.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No SKU found. Try again closer, or crop to just the code.',
          ),
        ),
      );
      return;
    }
    final me = widget.item?.id;
    String? owner(String s) {
      final n = norm(s);
      for (final i in st.items) {
        if (i.id != me && norm(i.sku) == n) {
          return 'Already on No ${i.no}: ${[i.marka, i.model].where((x) => x.isNotEmpty).join(' ')}';
        }
      }
      return null;
    }

    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Which one is the SKU?'),
              subtitle: Text('Tap to use it. You can still edit it after.'),
            ),
            for (final s in found)
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: Text(s),
                subtitle: owner(s) == null ? null : Text(owner(s)!),
                onTap: () => Navigator.pop(c, s),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (pick == null || !mounted) return;
    setState(() => c['sku']!.text = pick);
  }

  /// Crop the new photo, or a copy of the saved one.
  Future<void> cropCurrent() async {
    var src = newPhoto;
    if (src == null) {
      final url = removePhoto ? '' : '${x['imgUrl'] ?? x['thumbUrl'] ?? ''}';
      if (url.isEmpty) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        final r = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 30));
        if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
        src = await saveLocal(r.bodyBytes, 'saved.jpg');
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not load the photo to crop: $e')),
        );
        return;
      }
    }
    final out = await cropPhoto(src);
    if (out == null || !mounted) return;
    setState(() {
      newPhoto = out;
      removePhoto = false;
    });
  }

  /// Words for an image search: maker, SKU, brand, model, details, scale.
  String get searchWords => [
    for (final k in ['uretici', 'sku', 'marka', 'model', 'detay'])
      c[k]!.text.trim(),
    c['olcek']!.text.replaceAll(RegExp(r'[^0-9/:]'), ''),
  ].where((w) => w.isNotEmpty).join(' ');

  /// Mini GT item code without the -L / -R (left / right hand drive) suffix.
  String? get miniGtSku {
    final m = RegExp(
      r'MGT\d{3,6}',
      caseSensitive: false,
    ).firstMatch(c['sku']!.text);
    return m?.group(0)!.toUpperCase();
  }

  Future<void> openWeb(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the browser.')),
      );
    }
  }

  /// Downloads a picture from a link copied in the browser.
  Future<void> photoFromLink() async {
    final clip =
        (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    final ctl = TextEditingController(
      text: clip.startsWith('http') ? clip : '',
    );
    final link = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Picture from a link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'In the browser, long-press the picture and choose "Copy image link" (or "Copy image address"), then come back here.',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              autofocus: ctl.text.isEmpty,
              decoration: const InputDecoration(hintText: 'https://…'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, ctl.text.trim()),
            child: const Text('Use picture'),
          ),
        ],
      ),
    );
    if (link == null || link.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      List<int> bytes;
      if (link.startsWith('data:image')) {
        // Google Images thumbnails are often copied as data: links.
        bytes = UriData.parse(link).contentAsBytes();
      } else {
        final r = await http
            .get(Uri.parse(link))
            .timeout(const Duration(seconds: 30));
        final type = r.headers['content-type'] ?? '';
        if (r.statusCode != 200 ||
            !(type.startsWith('image/') ||
                type.isEmpty ||
                type.contains('octet'))) {
          throw Exception(
            r.statusCode != 200
                ? 'HTTP ${r.statusCode}'
                : 'that link is a page, not a picture',
          );
        }
        bytes = r.bodyBytes;
      }
      final saved = await saveLocal(Uint8List.fromList(bytes), 'web.jpg');
      if (!mounted) return;
      setState(() {
        newPhoto = saved;
        removePhoto = false;
      });
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Could not get the picture ($e). Or save it to the phone and use Gallery.',
          ),
        ),
      );
    }
  }

  Future<void> save(Store st) async {
    final o = read();
    if (parseAmt(c['tutar']!.text).err) {
      setState(
        () => err =
            'Could not read the price. Type a number or a sum like 27*0,71.',
      );
      return;
    }
    if ('${o['marka'] ?? ''}${o['model'] ?? ''}${o['detay'] ?? ''}'
        .trim()
        .isEmpty) {
      setState(() => err = 'Enter at least a brand, model or details.');
      return;
    }
    // Duplicate warning: another model with the same SKU.
    final sku = norm('${o['sku'] ?? ''}');
    final oldSku = norm(widget.item?.sku ?? '');
    if (sku.length >= 4 && sku != oldSku) {
      final same = st.items
          .where(
            (it) =>
                it.id != widget.item?.id &&
                it.durum != 'Satış Kaydı' &&
                norm(it.sku) == sku,
          )
          .toList();
      if (same.isNotEmpty) {
        final go = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('You already have this SKU'),
            content: Text(
              [
                for (final it in same.take(4))
                  '• ${st.catLabel(it.sheet)} No ${it.no}: ${[it.title, it.detay].where((x) => x.isNotEmpty).join(' · ')} (${statusLabel(it.durum)})',
                if (same.length > 4) '…and ${same.length - 4} more',
                '',
                'Save this one as well?',
              ].join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Go back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Save anyway'),
              ),
            ],
          ),
        );
        if (go != true) return;
      }
    }
    if ('${o['pb'] ?? ''}'.isEmpty) o['pb'] = 'TL';
    if (isNew || sheet != origSheet) o['ord'] = st.nextOrd(sheet);
    setState(() {
      saving = true;
      err = null;
    });
    try {
      if (newPhoto != null) {
        final (img, th) = await uploadPhoto(st.uid, newPhoto!);
        o['imgUrl'] = img;
        o['thumbUrl'] = th;
        o.remove('img');
        o.remove('thumb');
      } else if (removePhoto) {
        for (final k in ['imgUrl', 'thumbUrl', 'img', 'thumb']) {
          o.remove(k);
        }
      }
    } catch (e) {
      setState(() {
        saving = false;
        err =
            'The picture could not be uploaded ($e). Check the connection and press Save again, '
            'or remove the picture to save without it.';
      });
      return;
    }
    st.saveItem(o, id: widget.item?.id);
    if (widget.wishId != null) st.deleteWish(widget.wishId!);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(isNew ? 'Model added' : 'Saved')));
    Navigator.pop(context);
  }

  Future<void> sell(Store st) async {
    final amt = TextEditingController();
    var pb = 'TL';
    var date = todayStr();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Record a sale'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This model becomes "Sold" with the sale price and date. Deposit interest stops on the sale date.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amt,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Sale price'),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  for (final p in currencies)
                    ButtonSegment(value: p, label: Text(p)),
                ],
                selected: {pb},
                onSelectionChanged: (v) => set(() => pb = v.first),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text('Sale date ${fmtD(date)}'),
                onPressed: () async {
                  final p = await _pickDate(d, date);
                  if (p != null) set(() => date = p);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Save sale'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final a = parseAmt(amt.text);
    if (a.err || a.v == null || a.v! <= 0) {
      setState(() => err = 'Enter the sale price.');
      return;
    }
    st.sellItem(widget.item!, read(), price: a.v!, pb: pb, date: date);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Sale saved')));
    Navigator.pop(context);
  }

  Future<void> delete(Store st) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this model?'),
        content: const Text(
          'It is removed from your inventory. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PL.red),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    st.deleteItem(widget.item!);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Deleted')));
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void duplicate(Store st) {
    final o = EditorPage.copyFields(read());
    o['no'] = st.nextNo(sheet);
    o['tarih'] = todayStr();
    o['durum'] = 'Koleksiyon';
    if (removePhoto) {
      for (final k in ['imgUrl', 'thumbUrl', 'img', 'thumb']) {
        o.remove(k);
      }
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: EditorPage(prefill: o, photoPath: newPhoto),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final cur = read();
    final cost = st.money.calc(Item('', cur));
    final amt = parseAmt(c['tutar']!.text);
    final url = removePhoto ? '' : '${x['imgUrl'] ?? x['thumbUrl'] ?? ''}';
    final inHandNow = !isNew && inHand.contains(widget.item!.durum);

    Widget field(String k, String label, {String? hint}) {
      final opts = k == 'sku' ? <String>[] : _values(st, k);
      if (k == 'olcek' || k == 'malzeme') {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _PickField(
            controller: c[k]!,
            label: label,
            options: opts,
            counts: _counts(st, k),
            onChanged: () => setState(() {}),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _SuggestField(
          controller: c[k]!,
          label: label,
          hint: hint,
          options: opts,
          onChanged: () => setState(() {}),
          suffix: k == 'sku' && !kIsWeb
              ? IconButton(
                  tooltip: 'Read SKU from a photo',
                  icon: const Icon(Icons.photo_camera_outlined),
                  onPressed: () => scanSku(st),
                )
              : null,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'NEW MODEL' : 'EDIT NO ${widget.item!.no}'),
        actions: [
          if (!isNew)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'dup') duplicate(st);
                if (v == 'del') delete(st);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'dup', child: Text('Duplicate')),
                PopupMenuItem(value: 'del', child: Text('Delete')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          // Picture
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 180,
              color: PL.surface,
              child: newPhoto != null
                  ? localImage(newPhoto!, fit: BoxFit.contain)
                  : url.isNotEmpty
                  ? NetPhoto(imageUrl: url, fit: BoxFit.contain)
                  : const Center(
                      child: Icon(
                        Icons.directions_car_outlined,
                        size: 48,
                        color: PL.muted,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => pickPhoto(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
              ),
              TextButton.icon(
                onPressed: () => pickPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
              TextButton.icon(
                onPressed: () => openWeb(
                  'https://www.google.com/search?tbm=isch&q=${Uri.encodeQueryComponent(searchWords)}',
                ),
                icon: const Icon(Icons.image_search),
                label: const Text('Search images'),
              ),
              if (miniGtSku != null)
                TextButton.icon(
                  onPressed: () => openWeb(
                    'https://minigt.tsm-models.com/index.php?action=product-search&keywords=$miniGtSku',
                  ),
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Mini GT site'),
                ),
              TextButton.icon(
                onPressed: photoFromLink,
                icon: const Icon(Icons.link),
                label: const Text('Picture from link'),
              ),
              if (!kIsWeb && (newPhoto != null || url.isNotEmpty))
                TextButton.icon(
                  onPressed: cropCurrent,
                  icon: const Icon(Icons.crop),
                  label: const Text('Crop'),
                ),
              if (newPhoto != null || url.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() {
                    newPhoto = null;
                    removePhoto = true;
                  }),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  initialValue: st.cats.any((k) => k.id == sheet)
                      ? sheet
                      : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  isExpanded: true,
                  items: [
                    for (final k in st.cats)
                      DropdownMenuItem(
                        value: k.id,
                        child: Text(k.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      x['sheet'] = v;
                      if (isNew || v != origSheet) {
                        c['no']!.text = v == origSheet && !isNew
                            ? origNo
                            : '${st.nextNo(v)}';
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: c['no'],
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'No'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final f in _textFields)
            field(
              f[0],
              f[1],
              hint: f[0] == 'sku' ? 'leave empty if none' : null,
            ),
          field('detay', 'Details'),
          TextField(
            controller: c['tutar'],
            keyboardType: TextInputType.text,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Price',
              hintText: 'e.g. 4500 or 27*0,71',
              helperText: amt.err
                  ? null
                  : (amt.f != null ? '= ${nf(amt.v, 2)}' : null),
              errorText: amt.err ? 'Invalid amount' : null,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: [
              for (final p in currencies)
                ButtonSegment(value: p, label: Text(p)),
            ],
            selected: {currencies.contains(x['pb']) ? x['pb'] as String : 'TL'},
            onSelectionChanged: (v) => setState(() => x['pb'] = v.first),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(
                    '${x['tarih'] ?? ''}'.isEmpty
                        ? 'Date'
                        : fmtD('${x['tarih']}'),
                  ),
                  onPressed: () async {
                    final p = await _pickDate(context, '${x['tarih'] ?? ''}');
                    if (p != null) setState(() => x['tarih'] = p);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: durumValues.contains(x['durum'])
                      ? x['durum'] as String
                      : null,
                  decoration: const InputDecoration(labelText: 'Status'),
                  isExpanded: true,
                  items: [
                    for (final d in durumValues)
                      DropdownMenuItem(value: d, child: Text(statusLabel(d))),
                  ],
                  onChanged: (v) => setState(() => x['durum'] = v),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              'For pre-orders, use the payment date.',
              style: t.bodySmall?.copyWith(color: PL.muted),
            ),
          ),
          if (x['durum'] == 'Satıldı') ...[
            Text('Sale', style: t.titleSmall),
            const SizedBox(height: 6),
            TextField(
              controller: c['satisTutar'],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Sold for',
                hintText: 'leave empty if not known yet',
                errorText: parseAmt(c['satisTutar']!.text).err
                    ? 'Invalid amount'
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<String>(
                    segments: [
                      for (final p in currencies)
                        ButtonSegment(value: p, label: Text(p)),
                    ],
                    selected: {
                      currencies.contains(x['satisPb'])
                          ? x['satisPb'] as String
                          : 'TL',
                    },
                    onSelectionChanged: (v) =>
                        setState(() => x['satisPb'] = v.first),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(
                    '${x['satisTarih'] ?? ''}'.isEmpty
                        ? 'Sale date'
                        : fmtD('${x['satisTarih']}'),
                  ),
                  onPressed: () async {
                    final p = await _pickDate(
                      context,
                      '${x['satisTarih'] ?? ''}',
                    );
                    if (p != null) setState(() => x['satisTarih'] = p);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: c['note'],
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: cost.usd == null
                  ? const Text('Costs are shown once a date is entered.')
                  : Column(
                      children: [
                        _kv('Cost (USD)', usd2(cost.usd)),
                        _kv('Spent (TL)', tl(cost.harc)),
                        _kv('Days held', nf(cost.gun)),
                        _kv('Deposit interest', tl(cost.mev)),
                        _kv('Today, USD based', tl(cost.bUsd)),
                        _kv('Today, TL based', tl(cost.bTl)),
                        _kv(
                          'Min. asking price',
                          cost.min == null ? '–' : tl(cost.min),
                          hi: true,
                        ),
                      ],
                    ),
            ),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                err!,
                style: const TextStyle(color: Color(0xFFFF6B6B)),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (inHandNow) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: saving ? null : () => sell(st),
                    icon: const Icon(Icons.sell_outlined),
                    label: const Text('I sold it'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: saving ? null : () => save(st),
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(
                    saving
                        ? (newPhoto != null ? 'Uploading picture…' : 'Saving…')
                        : 'Save',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v, {bool hi = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(k)),
        Text(
          v,
          style: hi
              ? const TextStyle(color: PL.yellow, fontWeight: FontWeight.w700)
              : null,
        ),
      ],
    ),
  );
}

/// Distinct values already used for [field], most used first.
List<String> _values(Store st, String field) {
  final n = _counts(st, field);
  return n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
}

/// How many models use each value of [field].
Map<String, int> _counts(Store st, String field) {
  final n = <String, int>{};
  for (final it in st.items) {
    final v = it.s(field);
    if (v.isNotEmpty) n[v] = (n[v] ?? 0) + 1;
  }
  return n;
}

/// Field that picks from the values already used in the inventory, most
/// used first, with "Add ..." at the bottom for a new value. Nothing extra
/// is stored: a new value shows in the list once a model is saved with it.
class _PickField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final List<String> options;
  final Map<String, int> counts;
  final VoidCallback onChanged;
  const _PickField({
    required this.controller,
    required this.label,
    required this.options,
    required this.counts,
    required this.onChanged,
  });

  void set(String v) {
    controller.text = v;
    onChanged();
  }

  Future<void> addNew(BuildContext context) async {
    final ctl = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Add ${label.toLowerCase()}'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (x) => Navigator.pop(d, x),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, ctl.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty) set(v.trim());
  }

  Future<void> open(BuildContext context) async {
    final cur = controller.text.trim();
    final pick = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(s).size.height * .7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(label.toUpperCase(), style: PL.heading(18)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      ListTile(
                        title: Text(o),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${counts[o] ?? 0}',
                              style: const TextStyle(color: PL.muted),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.check,
                              color: o == cur ? PL.red : Colors.transparent,
                            ),
                          ],
                        ),
                        onTap: () => Navigator.pop(s, o),
                      ),
                    if (cur.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.close, color: PL.muted),
                        title: const Text(
                          'Clear',
                          style: TextStyle(color: PL.muted),
                        ),
                        onTap: () => Navigator.pop(s, ''),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.add, color: PL.red),
                title: Text('Add ${label.toLowerCase()}'),
                onTap: () => Navigator.pop(s, '\u0000add'),
              ),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !context.mounted) return;
    if (pick == '\u0000add') {
      await addNew(context);
    } else {
      set(pick);
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: () => open(context),
    child: InputDecorator(
      isEmpty: controller.text.trim().isEmpty,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.arrow_drop_down),
      ),
      child: Text(controller.text.trim()),
    ),
  );
}

Future<String?> _pickDate(BuildContext context, String current) async {
  final init = DateTime.tryParse(current) ?? DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(2000),
    lastDate: DateTime.now().add(const Duration(days: 730)),
  );
  return d == null ? null : todayStr(d);
}

/// Text field that suggests values already used in the inventory.
class _SuggestField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final List<String> options;
  final VoidCallback onChanged;
  final Widget? suffix;
  const _SuggestField({
    required this.controller,
    required this.label,
    this.hint,
    required this.options,
    required this.onChanged,
    this.suffix,
  });
  @override
  State<_SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<_SuggestField> {
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        if (widget.options.isEmpty) return const [];
        final hits = widget.options.where((o) {
          final l = o.toLowerCase();
          return l != q &&
              (q.isEmpty ||
                  l.startsWith(q) ||
                  l.contains(' $q') ||
                  l.contains(q));
        });
        return hits.take(8);
      },
      onSelected: (_) => widget.onChanged(),
      fieldViewBuilder: (context, ctl, fn, onSubmit) => TextField(
        controller: ctl,
        focusNode: fn,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => widget.onChanged(),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          suffixIcon: widget.suffix,
        ),
      ),
      optionsViewBuilder: (context, onSel, opts) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 6,
          color: PL.surface,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: 260,
              maxWidth: MediaQuery.of(context).size.width - 32,
            ),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in opts)
                  ListTile(dense: true, title: Text(o), onTap: () => onSel(o)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
