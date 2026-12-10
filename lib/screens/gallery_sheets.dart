// Gallery helpers: sheets, dialogs, the album cover page, Gallery settings
// and the "Seen in the Gallery" strip on the model page.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../crop.dart';
import '../local_files.dart';

import '../components.dart';
import '../gallery.dart';
import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../theme.dart';
import 'gallery_viewer.dart';
import 'model_detail.dart';

/// Pushes [page] with the store available to it.
Future<T?> pushScoped<T>(BuildContext context, Widget page) {
  final st = StoreScope.of(context);
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (_) => StoreScope(store: st, child: page),
    ),
  );
}

/// Bottom sheet with the store available to it.
Future<T?> sheetScoped<T>(
  BuildContext context,
  Widget Function(BuildContext) builder,
) {
  final st = StoreScope.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (c) => StoreScope(
      store: st,
      child: Builder(builder: builder),
    ),
  );
}

/// Square photo thumbnail with rounded corners.
class Thumb extends StatelessWidget {
  final String url;
  final double size;
  final double radius;
  const Thumb(this.url, {super.key, this.size = 52, this.radius = 10});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Container(
      width: size,
      height: size,
      color: PL.surface,
      child: url.isEmpty
          ? const Icon(Icons.photo_outlined, color: PL.muted, size: 20)
          : NetPhoto(
              imageUrl: url,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined, color: PL.muted),
            ),
    ),
  );
}

String modelName(Item it) {
  final t = it.title.isNotEmpty ? it.title : it.detay;
  return t.isEmpty ? 'Model ${it.no}' : t;
}

/// A model as a round-thumbnail chip. [onRemove] shows a small ×.
class ModelChip extends StatelessWidget {
  final Item item;
  final VoidCallback? onTap, onRemove, onAdd;
  final bool dashed;
  const ModelChip(
    this.item, {
    super.key,
    this.onTap,
    this.onRemove,
    this.onAdd,
    this.dashed = false,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: dashed ? Colors.transparent : PL.surface,
    shape: StadiumBorder(
      side: BorderSide(
        color: dashed ? PL.muted.withValues(alpha: .5) : PL.border,
      ),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onAdd ?? onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Thumb(item.thumbUrl, size: 28, radius: 14),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                modelName(item),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            if (onAdd != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.add, size: 18, color: PL.red),
            ],
            if (onRemove != null) ...[
              const SizedBox(width: 2),
              InkWell(
                onTap: onRemove,
                customBorder: const CircleBorder(),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close, size: 17, color: PL.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

void openModel(BuildContext context, Item it) =>
    pushScoped(context, ModelDetailPage(items: [it], initial: it));

Item? itemById(Store st, String id) {
  for (final it in st.items) {
    if (it.id == id) return it;
  }
  return null;
}

/// Asks for an album name. Returns null when cancelled.
Future<String?> askName(
  BuildContext context, {
  String title = 'New album',
  String initial = '',
  String action = 'Create',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Album name'),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: Text(action),
        ),
      ],
    ),
  ).then((v) => v == null || v.trim().isEmpty ? null : v.trim());
}

/// One-line caption editor.
Future<void> editCaption(BuildContext context, GPhoto p) async {
  final g = StoreScope.of(context).gallery;
  final c = TextEditingController(text: p.caption);
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Caption'),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 1,
        maxLength: 120,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'One line, optional'),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        if (p.caption.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(d, ''),
            child: const Text('Clear'),
          ),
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
  if (v != null) g.setCaption(p.id, v);
}

/// Crop or rotate a Gallery photo (phone). A model's own photo asks
/// whether to update the model photo or save a separate Gallery copy.
Future<void> cropGalleryPhoto(BuildContext context, GPhoto p) async {
  final st = StoreScope.of(context);
  final g = st.gallery;
  final messenger = ScaffoldMessenger.of(context);
  String src;
  try {
    final r = await http
        .get(Uri.parse(p.url))
        .timeout(const Duration(minutes: 2));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    src = await saveLocal(r.bodyBytes, 'gallery.jpg');
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not load the photo to crop: $e')),
    );
    return;
  }
  final out = await cropPhoto(src);
  if (out == null || !context.mounted) return;

  final model = p.isModelPhoto ? itemById(st, p.modelOf) : null;
  var mode = 'replace';
  if (model != null) {
    final m = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Save the edited photo'),
        content: Text('This is the model photo of ${modelName(model)}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(d, 'copy'),
            child: const Text('Separate Gallery photo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, 'model'),
            child: const Text('Update model photo too'),
          ),
        ],
      ),
    );
    if (m == null || !context.mounted) return;
    mode = m;
  }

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
          Expanded(child: Text('Saving the photo…')),
        ],
      ),
    ),
  );
  String? err;
  try {
    if (mode == 'model') {
      await g.updateModelPicture(p, model!, out);
    } else {
      final bytes = await readLocal(out);
      if (mode == 'copy') {
        await g.addEditedCopy(p, bytes);
      } else {
        await g.replacePicture(p, bytes);
      }
    }
  } catch (e) {
    err = 'Could not save the photo: $e';
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        err ??
            (mode == 'model'
                ? 'Saved. The model page shows the new photo too.'
                : mode == 'copy'
                ? 'Saved as a separate Gallery photo.'
                : 'Photo saved.'),
      ),
    ),
  );
}

/// Tick albums for [photoIds]. Photos are linked, never copied.
Future<void> addToAlbumSheet(BuildContext context, List<String> photoIds) =>
    sheetScoped(context, (c) => _AlbumPicker(photoIds));

class _AlbumPicker extends StatefulWidget {
  final List<String> photoIds;
  const _AlbumPicker(this.photoIds);
  @override
  State<_AlbumPicker> createState() => _AlbumPickerState();
}

class _AlbumPickerState extends State<_AlbumPicker> {
  final picked = <String>{};
  final dropped = <String>{};

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final n = widget.photoIds.length;
    final one = n == 1 ? g.photo(widget.photoIds.first) : null;
    int inAlbum(GAlbum a) => widget.photoIds
        .where((id) => g.photo(id)?.albums.contains(a.id) ?? false)
        .length;
    final albums = g.sortedAlbums;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      maxChildSize: .95,
      builder: (context, sc) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              one != null ? 'ALBUMS FOR THIS PHOTO' : 'ADD $n PHOTOS TO…',
              style: PL.display(24),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Tick one or more albums. Photos are linked, not copied.',
              style: TextStyle(color: PL.muted, fontSize: 13.5),
            ),
          ),
          Expanded(
            child: ListView(
              controller: sc,
              children: [
                ListTile(
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PL.muted.withValues(alpha: .5)),
                    ),
                    child: const Icon(Icons.add, color: PL.red),
                  ),
                  title: const Text('New album'),
                  onTap: () async {
                    final name = await askName(context);
                    if (name == null) return;
                    final id = g.createAlbum(name);
                    setState(() => picked.add(id));
                  },
                ),
                for (final a in albums)
                  Builder(
                    builder: (_) {
                      final k = inAlbum(a);
                      final all = k == n;
                      final on =
                          picked.contains(a.id) ||
                          (all && !dropped.contains(a.id));
                      final part = !on && k > 0 && !dropped.contains(a.id);
                      return ListTile(
                        leading: Thumb(g.coverOf(a)?.thumbUrl ?? '', size: 48),
                        title: Text(a.name),
                        subtitle: Text(
                          [
                            _photos(g.photosIn(a.id).length),
                            if (part) '$k of these already in',
                          ].join(' · '),
                        ),
                        trailing: Checkbox(
                          value: part ? null : on,
                          tristate: true,
                          onChanged: (_) => setState(() {
                            if (on) {
                              picked.remove(a.id);
                              if (all) dropped.add(a.id);
                            } else {
                              dropped.remove(a.id);
                              picked.add(a.id);
                            }
                          }),
                        ),
                        onTap: () => setState(() {
                          if (on) {
                            picked.remove(a.id);
                            if (all) dropped.add(a.id);
                          } else {
                            dropped.remove(a.id);
                            picked.add(a.id);
                          }
                        }),
                      );
                    },
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  onPressed: () {
                    g.addToAlbums(widget.photoIds, picked);
                    for (final a in dropped) {
                      g.removeFromAlbum(widget.photoIds, a);
                    }
                    Navigator.pop(context);
                  },
                  child: Text(
                    dropped.isEmpty && picked.isEmpty
                        ? 'Done'
                        : picked.isNotEmpty && dropped.isEmpty
                        ? 'Add to ${picked.length} album${picked.length == 1 ? '' : 's'}'
                        : 'Save',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Model links for one photo, several photos, or an album.
/// [current]: ids linked now (one photo or album); [suggest]: one-tap
/// suggestions (the album's models when linking a photo).
Future<void> modelLinkSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required List<String> Function() current,
  required void Function(String id) onAdd,
  void Function(String id)? onRemove,
  List<String> Function()? suggest,
  String suggestLabel = '',
}) => sheetScoped(
  context,
  (c) => _ModelLinker(
    title: title,
    hint: hint,
    current: current,
    onAdd: onAdd,
    onRemove: onRemove,
    suggest: suggest,
    suggestLabel: suggestLabel,
  ),
);

class _ModelLinker extends StatefulWidget {
  final String title, hint, suggestLabel;
  final List<String> Function() current;
  final void Function(String id) onAdd;
  final void Function(String id)? onRemove;
  final List<String> Function()? suggest;
  const _ModelLinker({
    required this.title,
    required this.hint,
    required this.current,
    required this.onAdd,
    this.onRemove,
    this.suggest,
    this.suggestLabel = '',
  });
  @override
  State<_ModelLinker> createState() => _ModelLinkerState();
}

class _ModelLinkerState extends State<_ModelLinker> {
  String q = '';
  final added = <String>{}; // for multi-photo linking (no live "current")

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final cur = {...widget.current(), ...added};
    final sugg = [
      for (final id in widget.suggest?.call() ?? const <String>[])
        if (!cur.contains(id)) ?itemById(st, id),
    ];
    final words = q.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final hits = q.trim().isEmpty
        ? const <Item>[]
        : st.items
              .where((it) => words.every((w) => it.searchText.contains(w)))
              .take(60)
              .toList();
    void add(String id) {
      widget.onAdd(id);
      setState(() => added.add(id));
    }

    void remove(String id) {
      widget.onRemove?.call(id);
      setState(() => added.remove(id));
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (context, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(widget.title.toUpperCase(), style: PL.display(24)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(
              widget.hint,
              style: const TextStyle(color: PL.muted, fontSize: 13.5),
            ),
          ),
          if (cur.isNotEmpty) ...[
            const _Label('Linked'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in cur)
                    if (itemById(st, id) case final it?)
                      ModelChip(
                        it,
                        onRemove: widget.onRemove == null && !added.contains(id)
                            ? null
                            : () => remove(id),
                      ),
                ],
              ),
            ),
          ],
          if (sugg.isNotEmpty) ...[
            _Label(widget.suggestLabel),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final it in sugg)
                    ModelChip(it, dashed: true, onAdd: () => add(it.id)),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: TextField(
              autofocus: cur.isEmpty && sugg.isEmpty,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search your ${st.items.length} models',
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          for (final it in hits)
            ListTile(
              leading: Thumb(it.thumbUrl, size: 46),
              title: Text(modelName(it), overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  it.uretici,
                  if (it.olcek.isNotEmpty) scaleText(it.olcek),
                  it.sku,
                ].where((x) => x.isNotEmpty).join(' · '),
                overflow: TextOverflow.ellipsis,
              ),
              trailing: cur.contains(it.id)
                  ? const CircleAvatar(
                      radius: 17,
                      backgroundColor: PL.red,
                      child: Icon(Icons.check, color: Colors.white, size: 19),
                    )
                  : const CircleAvatar(
                      radius: 17,
                      backgroundColor: PL.surface,
                      child: Icon(Icons.add, color: PL.muted, size: 19),
                    ),
              onTap: () => cur.contains(it.id)
                  ? (widget.onRemove != null || added.contains(it.id)
                        ? remove(it.id)
                        : null)
                  : add(it.id),
            ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11.5,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
        color: PL.muted,
      ),
    ),
  );
}

/// Links models to a single photo, offering the album's models.
void linkPhotoModels(BuildContext context, String photoId, {String? albumId}) {
  final g = StoreScope.of(context).gallery;
  final a = albumId == null ? null : g.album(albumId);
  modelLinkSheet(
    context,
    title: 'Models in this photo',
    hint: 'Optional. Only the models you link here are shown on this photo.',
    current: () => g.photo(photoId)?.models ?? const [],
    onAdd: (id) => g.linkModels([photoId], [id]),
    onRemove: (id) => g.unlinkModel(photoId, id),
    suggest: a == null ? null : () => g.album(a.id)?.models ?? const [],
    suggestLabel: a == null ? '' : 'Quick add from “${a.name}”',
  );
}

/// Links models to several photos at once (adds only).
void linkManyModels(BuildContext context, List<String> photoIds) {
  final g = StoreScope.of(context).gallery;
  modelLinkSheet(
    context,
    title: 'Link models to ${photoIds.length} photos',
    hint: 'Each model you tap is added to every selected photo.',
    current: () => const [],
    onAdd: (id) => g.linkModels(photoIds, [id]),
  );
}

void linkAlbumModels(BuildContext context, String albumId) {
  final g = StoreScope.of(context).gallery;
  modelLinkSheet(
    context,
    title: 'Models in this album',
    hint:
        'Optional. These describe the album as a whole; they are not added '
        'to its photos.',
    current: () => g.album(albumId)?.models ?? const [],
    onAdd: (id) =>
        g.setAlbumModels(albumId, {...?g.album(albumId)?.models, id}.toList()),
    onRemove: (id) => g.setAlbumModels(albumId, [
      for (final m in g.album(albumId)?.models ?? const <String>[])
        if (m != id) m,
    ]),
  );
}

/// Delete from the Gallery (All photos). Returns true when confirmed.
Future<bool> confirmDelete(BuildContext context, List<GPhoto> list) async {
  final g = StoreScope.of(context).gallery;
  final st = StoreScope.of(context);
  final albumIds = {for (final p in list) ...p.albums};
  final names = [for (final id in albumIds) ?g.album(id)?.name];
  final models = list.where((p) => p.isModelPhoto).toList();
  final allModel = models.length == list.length;
  final n = list.length;
  final what = n == 1 ? 'this photo' : '$n photos';
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      icon: const Icon(Icons.delete_outline, color: Color(0xFFFF6B6B)),
      title: Text(allModel ? 'Remove from Gallery?' : 'Delete $what?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            names.isEmpty
                ? 'It will be removed from All photos.'
                : 'It will be removed from All photos and from '
                      '${names.length == 1 ? 'the album' : '${names.length} albums'}: '
                      '${names.join(', ')}.',
          ),
          if (!allModel) ...[
            const SizedBox(height: 8),
            const Text("This can't be undone."),
          ],
          if (models.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: PL.blue.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PL.blue.withValues(alpha: .35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: PL.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      models.length == 1
                          ? 'The model photo of ${itemById(st, models.first.modelOf) == null ? 'a model' : modelName(itemById(st, models.first.modelOf)!)} '
                                'leaves the Gallery only. It stays on its model page.'
                          : '${models.length} model photos leave the Gallery only. '
                                'They stay on their model pages.',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFF6B6B),
            foregroundColor: PL.surface2,
          ),
          onPressed: () => Navigator.pop(d, true),
          child: Text(allModel ? 'Remove' : 'Delete'),
        ),
      ],
    ),
  );
  if (ok == true) g.deletePhotos(list.map((p) => p.id));
  return ok == true;
}

/// Remove from one album; photos stay in All photos.
Future<bool> confirmRemove(
  BuildContext context,
  List<GPhoto> list,
  GAlbum album,
) async {
  final g = StoreScope.of(context).gallery;
  final n = list.length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      icon: const Icon(Icons.photo_album_outlined),
      title: const Text('Remove from album?'),
      content: Text(
        '${n == 1 ? 'The photo leaves' : '$n photos leave'} “${album.name}” only. '
        '${n == 1 ? 'It stays' : 'They stay'} in All photos and in any other albums.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (ok == true) g.removeFromAlbum(list.map((p) => p.id), album.id);
  return ok == true;
}

// ---------------- album cover ----------------

class AlbumCoverPage extends StatefulWidget {
  final String albumId;
  const AlbumCoverPage(this.albumId, {super.key});
  @override
  State<AlbumCoverPage> createState() => _AlbumCoverPageState();
}

class _AlbumCoverPageState extends State<AlbumCoverPage> {
  String? pick; // '' = random

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final a = g.album(widget.albumId);
    if (a == null) return const Scaffold();
    final list = g.photosIn(a.id);
    final choice = pick ?? a.cover;
    final random = choice.isEmpty;
    final preview = random ? g.coverOf(a) : g.photo(choice);
    Widget option(bool on, IconData icon, String t, String s, VoidCallback f) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Material(
            color: on ? PL.red.withValues(alpha: .1) : PL.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: on ? PL.red : PL.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: f,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      on ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: on ? PL.red : PL.muted,
                    ),
                    const SizedBox(width: 12),
                    Icon(icon, size: 20, color: on ? PL.red : PL.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            s,
                            style: const TextStyle(
                              color: PL.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: const Text('ALBUM COVER'),
        actions: [
          TextButton(
            onPressed: () {
              g.setCover(a.id, choice);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  Thumb(preview?.thumbUrl ?? '', size: 104, radius: 16),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.name.toUpperCase(), style: PL.display(24)),
                        const SizedBox(height: 6),
                        const Text(
                          'How the card looks in Albums',
                          style: TextStyle(color: PL.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: option(
              random,
              Icons.shuffle,
              'Surprise me',
              'A random photo from the album, new each time you open Albums',
              () => setState(() => pick = ''),
            ),
          ),
          SliverToBoxAdapter(
            child: option(
              !random,
              Icons.touch_app_outlined,
              'This photo',
              'Tap one below. It stays until you change it',
              () => setState(
                () => pick = list.isEmpty ? '' : (preview ?? list.first).id,
              ),
            ),
          ),
          SliverGrid.count(
            crossAxisCount: MediaQuery.sizeOf(context).width >= 800 ? 6 : 3,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
            children: [
              for (final p in list)
                GestureDetector(
                  onTap: () => setState(() => pick = p.id),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NetPhoto(imageUrl: p.thumbUrl, fit: BoxFit.cover),
                      if (!random && p.id == choice) ...[
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: PL.red, width: 3),
                          ),
                        ),
                        Positioned(
                          left: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: PL.red,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'COVER',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------- settings ----------------

String _photos(int n) => '$n photo${n == 1 ? '' : 's'}';

String _size(int b) => b >= 1 << 30
    ? '${(b / (1 << 30)).toStringAsFixed(1)} GB'
    : '${(b / (1 << 20)).toStringAsFixed(b < 10 << 20 ? 1 : 0)} MB';

/// Reads the date taken of earlier uploads, with a progress dialog.
Future<void> _readDates(BuildContext context) async {
  final g = StoreScope.of(context).gallery;
  final prog = ValueNotifier<(int, int)>((0, g.undated.length));
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: ValueListenableBuilder<(int, int)>(
        valueListenable: prog,
        builder: (_, v, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Reading photo dates… ${v.$1} of ${v.$2}'),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: v.$2 == 0 ? null : v.$1 / v.$2),
          ],
        ),
      ),
    ),
  );
  final found = await g.readDates(progress: (d, t) => prog.value = (d, t));
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        found == 0
            ? 'No camera dates found; those photos keep the date added.'
            : 'Found the date taken for ${_photos(found)}.',
      ),
    ),
  );
}

class GallerySettingsPage extends StatelessWidget {
  const GallerySettingsPage({super.key});

  static void open(BuildContext context) =>
      pushScoped(context, const GallerySettingsPage());

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final albums = g.sortedAlbums;
    final own = g.photos.where((p) => !p.isModelPhoto).length;
    final mp = g.photos.length - own;
    Widget radio(String v, String t, [String? s]) => RadioListTile<String>(
      value: v,
      title: Text(t),
      subtitle: s == null ? null : Text(s),
      activeColor: PL.red,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('GALLERY SETTINGS')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          SectionCard(
            title: 'Storage',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('Gallery photos')),
                    Text(
                      _size(g.bytesUsed),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$own photos at full resolution'
                  '${mp > 0 ? ' · $mp model photos reuse their model\'s file' : ''}',
                  style: const TextStyle(color: PL.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (!kIsWeb && g.undated.isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionCard(
              title: 'Photo dates',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Photos are sorted by the date they were taken. '
                    '${_photos(g.undated.length)} added before this update '
                    'still use the date added.',
                    style: const TextStyle(color: PL.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _readDates(context),
                    icon: const Icon(Icons.event_outlined),
                    label: const Text('Read their dates'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SectionCard(
            title: 'Album order',
            child: RadioGroup<String>(
              groupValue: g.order,
              onChanged: (v) => g.setOrder(v ?? 'recent'),
              child: Column(
                children: [
                  radio(
                    'recent',
                    'Latest activity first',
                    'Albums you added photos to recently come first',
                  ),
                  radio('name', 'Name, A to Z'),
                  radio('own', 'My own order', 'Drag albums with the handle'),
                ],
              ),
            ),
          ),
          if (g.order == 'own' && albums.isNotEmpty) ...[
            const SizedBox(height: 12),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (a, b) {
                final l = List.of(albums);
                final x = l.removeAt(a);
                l.insert(b, x);
                g.reorderAlbums(l);
              },
              children: [
                for (var i = 0; i < albums.length; i++)
                  Card(
                    key: ValueKey(albums[i].id),
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      leading: Thumb(
                        g.coverOf(albums[i])?.thumbUrl ?? '',
                        size: 44,
                      ),
                      title: Text(albums[i].name),
                      subtitle: Text(_photos(g.photosIn(albums[i].id).length)),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: const Icon(
                          Icons.drag_indicator,
                          color: PL.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------- model page strip ----------------

/// "Seen in the Gallery" on a model page: photos linked to the model and
/// the albums that list it. Hidden when there are none.
class SeenInGallery extends StatelessWidget {
  final Item item;
  const SeenInGallery({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final photos = g.photosOfModel(item.id);
    final albums = g.albumsOfModel(item.id);
    if (photos.isEmpty && albums.isEmpty) return const SizedBox.shrink();
    void open(int i) => pushScoped(
      context,
      GalleryViewer(ids: [for (final p in photos) p.id], index: i),
    );
    final shown = photos.take(4).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        title: 'Seen in the Gallery',
        trailing: photos.length > 4
            ? TextButton(
                onPressed: () => open(0),
                child: Text('All ${photos.length} ›'),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (shown.isNotEmpty)
              Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: i >= shown.length
                          ? const SizedBox()
                          : AspectRatio(
                              aspectRatio: 1,
                              child: GestureDetector(
                                onTap: () => open(i),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      NetPhoto(
                                        imageUrl: shown[i].thumbUrl,
                                        fit: BoxFit.cover,
                                      ),
                                      if (i == 3 && photos.length > 4)
                                        Container(
                                          color: PL.bg.withValues(alpha: .65),
                                          alignment: Alignment.center,
                                          child: Text(
                                            '+${photos.length - 3}',
                                            style: PL.display(22),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            if (albums.isNotEmpty) ...[
              if (shown.isNotEmpty) const SizedBox(height: 10),
              Text(
                'In ${albums.length == 1 ? 'the album' : '${albums.length} albums'}: '
                '${albums.map((a) => a.name).join(', ')}',
                style: const TextStyle(color: PL.muted, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// On the model photo: adds the model's own photo to the Gallery (same
/// file, no copy), or opens it there when it is already in.
class AddToGalleryButton extends StatelessWidget {
  final Item item;
  const AddToGalleryButton({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final have = g.modelPhotoEntry(item);
    return Material(
      color: PL.bg.withValues(alpha: .85),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PL.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          if (have != null) {
            pushScoped(context, GalleryViewer(ids: [have.id], index: 0));
            return;
          }
          g.addModelPhoto(item);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Added to the Gallery. It uses this same photo, and the '
                'Gallery never deletes it from this page.',
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                have != null
                    ? Icons.photo_library
                    : Icons.add_photo_alternate_outlined,
                size: 18,
                color: have != null ? PL.green : PL.red,
              ),
              const SizedBox(width: 6),
              Text(
                have != null ? 'In the Gallery' : 'Add to Gallery',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
