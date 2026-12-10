// Gallery tab: All photos (default) and Albums, plus the album page.
// Photos show in 1, 2 or 3 columns (remembered); long-press selects.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../gallery.dart';
import '../net_photo.dart';
import '../store.dart';
import '../theme.dart';
import 'gallery_sheets.dart';
import 'gallery_viewer.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Columns actually drawn: on a PC screen 1/2/3 become 2/4/6 across.
int _across(BuildContext context, int cols) =>
    MediaQuery.sizeOf(context).width >= 800 ? cols * 2 : cols;

/// Asks camera or phone gallery (phone), then uploads.
Future<void> addPhotos(BuildContext context, {String? albumId}) async {
  final g = StoreScope.of(context).gallery;
  final picker = ImagePicker();
  ImageSource? src = ImageSource.gallery;
  if (!kIsWeb) {
    src = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ADD PHOTOS', style: PL.display(24)),
              const SizedBox(height: 6),
              Text(
                albumId == null
                    ? 'Nothing to fill in. Albums, captions and models can come later, or never.'
                    : 'They go into this album and into All photos.',
                style: const TextStyle(color: PL.muted, fontSize: 13.5),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final (s, icon, t, sub) in [
                    (
                      ImageSource.camera,
                      Icons.photo_camera_outlined,
                      'Take a photo',
                      '',
                    ),
                    (
                      ImageSource.gallery,
                      Icons.photo_library_outlined,
                      'From the phone',
                      'pick one or many',
                    ),
                  ]) ...[
                    if (s == ImageSource.gallery) const SizedBox(width: 12),
                    Expanded(
                      child: Material(
                        color: PL.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: PL.border),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.pop(c, s),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Column(
                              children: [
                                Icon(icon, color: PL.red, size: 32),
                                const SizedBox(height: 8),
                                Text(
                                  t,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (sub.isNotEmpty)
                                  Text(
                                    sub,
                                    style: const TextStyle(
                                      color: PL.muted,
                                      fontSize: 12,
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
            ],
          ),
        ),
      ),
    );
  }
  if (src == null) return;
  final files = src == ImageSource.camera
      ? [?await picker.pickImage(source: ImageSource.camera)]
      : await picker.pickMultiImage();
  if (files.isEmpty) return;
  g.uploadFiles(files, albumId: albumId);
}

/// Bar shown while photos upload.
class UploadBar extends StatelessWidget {
  const UploadBar({super.key});
  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    return ValueListenableBuilder<UploadState?>(
      valueListenable: g.upload,
      builder: (context, u, _) {
        if (u == null) return const SizedBox.shrink();
        final finished = u.done >= u.total;
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: const Color(0xFF262A33),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PL.border),
          ),
          child: Row(
            children: [
              Icon(
                u.error != null
                    ? Icons.error_outline
                    : finished
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_upload_outlined,
                color: u.error != null ? const Color(0xFFFF6B6B) : PL.red,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      u.error ??
                          (finished
                              ? '${u.total} photo${u.total == 1 ? '' : 's'} added'
                              : 'Uploading ${u.done + 1} of ${u.total} · full resolution'),
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    const SizedBox(height: 7),
                    LinearProgressIndicator(
                      value: u.total == 0 ? null : u.done / u.total,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 1 / 2 / 3 column picker.
class ColsPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const ColsPicker({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: PL.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: PL.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final n in [1, 2, 3])
          Tooltip(
            message: '$n column${n == 1 ? '' : 's'}',
            child: GestureDetector(
              onTap: () => onChanged(n),
              child: Container(
                width: 38,
                height: 30,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(
                  color: n == value ? PL.red : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: _MiniGrid(n, n == value ? Colors.white : PL.muted),
              ),
            ),
          ),
      ],
    ),
  );
}

class _MiniGrid extends StatelessWidget {
  final int n;
  final Color color;
  const _MiniGrid(this.n, this.color);
  @override
  Widget build(BuildContext context) {
    const size = 16.0, gap = 2.0;
    final cell = (size - gap * (n - 1)) / n;
    return SizedBox(
      width: size,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var r = 0; r < n; r++)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var c = 0; c < n; c++)
                  Container(
                    width: cell,
                    height: cell,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Selection state shared by All photos and the album page.
mixin _Selecting<T extends StatefulWidget> on State<T> {
  final sel = <String>{};
  bool get selecting => sel.isNotEmpty;

  void toggle(String id) => setState(() {
    if (!sel.remove(id)) sel.add(id);
  });

  void clearSel() => setState(sel.clear);

  Widget selectionBar(List<GPhoto> all) => Container(
    color: PL.surface2,
    padding: EdgeInsets.fromLTRB(
      6,
      MediaQuery.paddingOf(context).top + 6,
      12,
      6,
    ),
    child: Row(
      children: [
        IconButton(icon: const Icon(Icons.close), onPressed: clearSel),
        const SizedBox(width: 4),
        Expanded(child: Text('${sel.length} SELECTED', style: PL.display(24))),
        TextButton(
          onPressed: () => setState(
            () => sel.length == all.length
                ? sel.clear()
                : sel.addAll(all.map((p) => p.id)),
          ),
          child: Text(sel.length == all.length ? 'Select none' : 'Select all'),
        ),
      ],
    ),
  );

  Widget actionBar({GAlbum? album}) {
    final g = StoreScope.of(context).gallery;
    final ids = sel.toList();
    final list = [for (final id in ids) ?g.photo(id)];
    Widget act(IconData i, String t, VoidCallback f, [Color? c]) => Expanded(
      child: InkWell(
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(i, color: c),
              const SizedBox(height: 4),
              Text(t, style: TextStyle(fontSize: 12, color: c)),
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: PL.surface2,
        border: Border(top: BorderSide(color: PL.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            act(Icons.library_add_outlined, 'Add to album', () async {
              await addToAlbumSheet(context, ids);
              clearSel();
            }),
            act(Icons.link, 'Link models', () => linkManyModels(context, ids)),
            if (album != null)
              act(Icons.remove_circle_outline, 'Remove', () async {
                if (await confirmRemove(context, list, album)) clearSel();
              }, const Color(0xFFFF8A8A))
            else
              act(Icons.delete_outline, 'Delete', () async {
                if (await confirmDelete(context, list)) clearSel();
              }, const Color(0xFFFF8A8A)),
          ],
        ),
      ),
    );
  }

  /// Photos as a grid (2-3 across) or a 1-column feed with captions.
  List<Widget> photoSlivers(
    List<GPhoto> list,
    int cols,
    void Function(int i) open,
  ) {
    final across = _across(context, cols);
    if (across == 1) {
      return [
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (_, i) => _FeedItem(
            photo: list[i],
            selected: sel.contains(list[i].id),
            selecting: selecting,
            onTap: () => selecting ? toggle(list[i].id) : open(i),
            onLongPress: () => toggle(list[i].id),
          ),
        ),
      ];
    }
    return [
      SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: across,
          mainAxisSpacing: 3,
          crossAxisSpacing: 3,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => PhotoTile(
          photo: list[i],
          selected: sel.contains(list[i].id),
          selecting: selecting,
          onTap: () => selecting ? toggle(list[i].id) : open(i),
          onLongPress: () => toggle(list[i].id),
        ),
      ),
    ];
  }
}

class PhotoTile extends StatelessWidget {
  final GPhoto photo;
  final bool selected, selecting;
  final VoidCallback onTap, onLongPress;
  const PhotoTile({
    super.key,
    required this.photo,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final p = photo;
    Widget badge(IconData i, [String t = '']) => Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 13, color: Colors.white),
          if (t.isNotEmpty) ...[
            const SizedBox(width: 3),
            Text(t, style: const TextStyle(fontSize: 11)),
          ],
        ],
      ),
    );
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedScale(
        scale: selected ? .9 : 1,
        duration: const Duration(milliseconds: 120),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: PL.surface,
              child: NetPhoto(
                imageUrl: p.thumbUrl,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) =>
                    const Icon(Icons.broken_image_outlined, color: PL.muted),
              ),
            ),
            if (!selecting)
              Positioned(
                right: 5,
                bottom: 5,
                child: Row(
                  children: [
                    if (p.isModelPhoto) badge(Icons.directions_car, 'Model'),
                    if (p.models.isNotEmpty && !p.isModelPhoto)
                      badge(Icons.link, '${p.models.length}'),
                    if (p.caption.isNotEmpty) badge(Icons.notes),
                  ],
                ),
              ),
            if (selected)
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: PL.red, width: 3),
                ),
              ),
            if (selecting)
              Positioned(
                left: 6,
                top: 6,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? PL.red : Colors.black26,
                    border: Border.all(
                      color: selected ? PL.red : Colors.white,
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedItem extends StatelessWidget {
  final GPhoto photo;
  final bool selected, selecting;
  final VoidCallback onTap, onLongPress;
  const _FeedItem({
    required this.photo,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onLongPress,
  });
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final p = photo;
    final w = MediaQuery.sizeOf(context).width;
    final names = [
      for (final id in p.models)
        if (itemById(st, id) case final it?) modelName(it),
    ];
    final d = p.addedAt;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: p.ratio == null
                      ? null
                      : (w / p.ratio!).clamp(160.0, w * 1.4),
                  child: NetPhoto(
                    imageUrl: p.url,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        NetPhoto(imageUrl: p.thumbUrl, fit: BoxFit.cover),
                  ),
                ),
                if (selecting)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        border: selected
                            ? Border.all(color: PL.red, width: 4)
                            : null,
                      ),
                      alignment: Alignment.topLeft,
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: selected ? PL.red : Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            if (p.caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text(
                  p.caption,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                [
                  '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}',
                  if (p.isModelPhoto) 'Model photo',
                  ...names,
                ].join(' · '),
                style: const TextStyle(color: PL.muted, fontSize: 12.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Gallery tab ----------------

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});
  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> with _Selecting {
  bool albumsView = false;

  @override
  Widget build(BuildContext context) {
    final g = StoreScope.of(context).gallery;
    final photos = g.photos;
    sel.removeWhere((id) => g.photo(id) == null);
    final wide = MediaQuery.sizeOf(context).width >= 800;

    final header = <Widget>[
      SliverToBoxAdapter(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: CheckeredStrip(cell: 5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text('GALLERY', style: PL.display(wide ? 36 : 32)),
                    ),
                    if (wide) ...[
                      FilledButton.icon(
                        onPressed: () => addPhotos(context),
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Add photos'),
                      ),
                      const SizedBox(width: 4),
                    ],
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, color: PL.muted),
                      onSelected: (v) {
                        if (v == 'settings') GallerySettingsPage.open(context);
                        if (v == 'new') _newAlbum();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'new', child: Text('New album')),
                        PopupMenuItem(
                          value: 'settings',
                          child: Text('Gallery settings'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _Switch(
                    albums: albumsView,
                    onChanged: (v) => setState(() {
                      albumsView = v;
                      sel.clear();
                      if (v) g.coverSeed++; // new random covers per visit
                    }),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          albumsView
                              ? '${g.albums.length} album${g.albums.length == 1 ? '' : 's'}'
                              : '${photos.length} photo${photos.length == 1 ? '' : 's'}',
                          style: const TextStyle(
                            color: PL.muted,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (!albumsView && photos.isNotEmpty)
                        ColsPicker(value: g.cols, onChanged: g.setCols),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    ];

    final List<Widget> body;
    if (albumsView) {
      body = _albumSlivers(g);
    } else if (photos.isEmpty) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _Empty(loading: !g.loaded, onAdd: () => addPhotos(context)),
        ),
      ];
    } else {
      // Month sections, newest first, each with its own grid.
      body = [];
      final groups = <String, List<GPhoto>>{};
      for (final p in photos) {
        final d = p.addedAt;
        groups
            .putIfAbsent('${_months[d.month - 1]} ${d.year}', () => [])
            .add(p);
      }
      for (final e in groups.entries) {
        body.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(e.key.toUpperCase(), style: PL.heading(20)),
                  ),
                  if (selecting)
                    GestureDetector(
                      onTap: () =>
                          setState(() => sel.addAll(e.value.map((p) => p.id))),
                      child: const Text(
                        'Select month',
                        style: TextStyle(color: PL.muted, fontSize: 13),
                      ),
                    )
                  else
                    Text(
                      '${e.value.length} photo${e.value.length == 1 ? '' : 's'}',
                      style: const TextStyle(color: PL.muted, fontSize: 13),
                    ),
                ],
              ),
            ),
          ),
        );
        body.addAll(
          photoSlivers(e.value, g.cols, (i) {
            pushScoped(
              context,
              GalleryViewer(
                ids: [for (final p in photos) p.id],
                index: photos.indexOf(e.value[i]),
              ),
            );
          }),
        );
      }
      body.add(const SliverToBoxAdapter(child: SizedBox(height: 96)));
    }

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (did, _) {
        if (!did) clearSel();
      },
      child: Scaffold(
        body: Column(
          children: [
            if (selecting) selectionBar(photos),
            Expanded(
              child: CustomScrollView(
                slivers: [if (!selecting) ...header, ...body],
              ),
            ),
            const UploadBar(),
          ],
        ),
        floatingActionButton: selecting || wide || albumsView
            ? (albumsView && !wide
                  ? FloatingActionButton(
                      tooltip: 'New album',
                      backgroundColor: PL.red,
                      foregroundColor: Colors.white,
                      onPressed: _newAlbum,
                      child: const Icon(Icons.create_new_folder_outlined),
                    )
                  : null)
            : FloatingActionButton.large(
                tooltip: 'Add photos',
                backgroundColor: PL.red,
                foregroundColor: Colors.white,
                onPressed: () => addPhotos(context),
                child: const Icon(Icons.add_photo_alternate_outlined, size: 32),
              ),
        bottomNavigationBar: selecting && !albumsView ? actionBar() : null,
      ),
    );
  }

  Future<void> _newAlbum() async {
    final name = await askName(context);
    if (name == null || !mounted) return;
    final id = StoreScope.of(context).gallery.createAlbum(name);
    pushScoped(context, AlbumPage(albumId: id));
  }

  List<Widget> _albumSlivers(Gallery g) {
    final albums = g.sortedAlbums;
    final across = MediaQuery.sizeOf(context).width >= 800 ? 4 : 2;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: across,
            mainAxisSpacing: 16,
            crossAxisSpacing: 14,
            childAspectRatio: .78,
          ),
          itemCount: albums.length + 1,
          itemBuilder: (_, i) {
            if (i == albums.length) {
              return _NewAlbumCard(onTap: _newAlbum);
            }
            final a = albums[i];
            return _AlbumCard(
              album: a,
              cover: g.coverOf(a),
              count: g.photosIn(a.id).length,
              onTap: () => pushScoped(context, AlbumPage(albumId: a.id)),
            );
          },
        ),
      ),
    ];
  }
}

class _Switch extends StatelessWidget {
  final bool albums;
  final ValueChanged<bool> onChanged;
  const _Switch({required this.albums, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    Widget half(bool on, IconData i, String t, bool v) => Expanded(
      child: GestureDetector(
        onTap: () => onChanged(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: on ? PL.red : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(i, size: 19, color: on ? Colors.white : PL.muted),
              const SizedBox(width: 8),
              Text(
                t,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: on ? Colors.white : PL.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: PL.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: PL.border),
        ),
        child: Row(
          children: [
            half(!albums, Icons.grid_view, 'All photos', false),
            half(albums, Icons.photo_album_outlined, 'Albums', true),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool loading;
  final VoidCallback onAdd;
  const _Empty({required this.loading, required this.onAdd});
  @override
  Widget build(BuildContext context) => Center(
    child: loading
        ? const CircularProgressIndicator()
        : Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CarArt(width: 220, color: PL.muted.withValues(alpha: .35)),
                const SizedBox(height: 16),
                Text('YOUR GALLERY IS EMPTY', style: PL.display(22)),
                const SizedBox(height: 6),
                const Text(
                  'Add photos of your shelves, desk shots, unboxings…',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PL.muted),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Add photos'),
                ),
              ],
            ),
          ),
  );
}

class _AlbumCard extends StatelessWidget {
  final GAlbum album;
  final GPhoto? cover;
  final int count;
  final VoidCallback onTap;
  const _AlbumCard({
    required this.album,
    required this.cover,
    required this.count,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              color: PL.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PL.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (cover != null)
                  NetPhoto(imageUrl: cover!.thumbUrl, fit: BoxFit.cover)
                else
                  const Icon(
                    Icons.photo_album_outlined,
                    color: PL.muted,
                    size: 40,
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [.55, 1],
                      colors: [Color(0x00000000), Color(0x8C000000)],
                    ),
                  ),
                ),
                if (album.cover.isEmpty && count > 1)
                  const Positioned(
                    left: 10,
                    bottom: 10,
                    child: Icon(Icons.shuffle, size: 18),
                  ),
                Positioned(
                  right: 10,
                  bottom: 8,
                  child: Text('$count', style: PL.display(22)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          album.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        Text(
          '$count photo${count == 1 ? '' : 's'}',
          style: const TextStyle(color: PL.muted, fontSize: 12.5),
        ),
      ],
    ),
  );
}

class _NewAlbumCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NewAlbumCard({required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              color: PL.surface2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF3A3F4B), width: 2),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline, color: PL.red, size: 40),
                SizedBox(height: 8),
                Text('New album', style: TextStyle(color: PL.muted)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

// ---------------- album page ----------------

class AlbumPage extends StatefulWidget {
  final String albumId;
  const AlbumPage({super.key, required this.albumId});
  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> with _Selecting {
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final g = st.gallery;
    final a = g.album(widget.albumId);
    if (a == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This album was deleted.')),
      );
    }
    final list = g.photosIn(a.id);
    sel.removeWhere((id) => !list.any((p) => p.id == id));
    final cover = g.coverOf(a);
    final models = [for (final id in a.models) ?itemById(st, id)];
    final wide = MediaQuery.sizeOf(context).width >= 800;

    final hero = SliverAppBar(
      pinned: true,
      expandedHeight: wide ? 320 : 280,
      backgroundColor: PL.bg,
      actions: [
        if (list.isNotEmpty)
          IconButton(
            tooltip: 'Select',
            icon: const Icon(Icons.checklist),
            onPressed: () => setState(() => sel.add(list.first.id)),
          ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'rename':
                final n = await askName(
                  context,
                  title: 'Rename album',
                  initial: a.name,
                  action: 'Save',
                );
                if (n != null) g.renameAlbum(a.id, n);
              case 'cover':
                pushScoped(context, AlbumCoverPage(a.id));
              case 'models':
                linkAlbumModels(context, a.id);
              case 'delete':
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: const Text('Delete album?'),
                    content: Text(
                      'Only the album “${a.name}” is deleted. Its ${list.length} '
                      'photos stay in All photos.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: const Text('Delete album'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  Navigator.pop(context);
                  g.deleteAlbum(a.id);
                }
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Rename')),
            PopupMenuItem(value: 'cover', child: Text('Album cover')),
            PopupMenuItem(value: 'models', child: Text('Models in this album')),
            PopupMenuItem(value: 'delete', child: Text('Delete album')),
          ],
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsetsDirectional.only(
          start: 56,
          bottom: 14,
          end: 16,
        ),
        title: Text(
          a.name.toUpperCase(),
          style: PL.display(24),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (cover != null)
              NetPhoto(imageUrl: cover.url, fit: BoxFit.cover)
            else
              ColoredBox(color: PL.surface),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .3, .5, 1],
                  colors: [
                    Color(0x80000000),
                    Color(0x00000000),
                    Color(0x00000000),
                    PL.bg,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final info = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${list.length} photo${list.length == 1 ? '' : 's'}',
              style: const TextStyle(color: PL.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(width: 3, height: 16, color: PL.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'MODELS IN THIS ALBUM',
                    style: PL.heading(17).copyWith(letterSpacing: 1.1),
                  ),
                ),
                TextButton(
                  onPressed: () => linkAlbumModels(context, a.id),
                  child: Text(models.isEmpty ? 'Link' : 'Edit'),
                ),
              ],
            ),
            if (models.isEmpty)
              const Text(
                'Optional. Link the models this album is about.',
                style: TextStyle(color: PL.muted, fontSize: 13),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final it in models)
                    ModelChip(it, onTap: () => openModel(context, it)),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'For the album as a whole, not every photo',
                style: TextStyle(color: PL.muted, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 14),
            if (list.isNotEmpty)
              Row(
                children: [
                  const Spacer(),
                  ColsPicker(value: g.cols, onChanged: g.setCols),
                ],
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (did, _) {
        if (!did) clearSel();
      },
      child: Scaffold(
        body: Column(
          children: [
            if (selecting) selectionBar(list),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  if (!selecting) ...[hero, info],
                  if (list.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            const Text(
                              'No photos in this album yet.',
                              style: TextStyle(color: PL.muted),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  addPhotos(context, albumId: a.id),
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                              ),
                              label: const Text('Add new photos'),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Or long-press photos in All photos and choose Add to album.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: PL.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ...photoSlivers(
                    list,
                    g.cols,
                    (i) => pushScoped(
                      context,
                      GalleryViewer(
                        ids: [for (final p in list) p.id],
                        index: i,
                        albumId: a.id,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 100)),
                ],
              ),
            ),
            const UploadBar(),
          ],
        ),
        floatingActionButton: selecting
            ? null
            : FloatingActionButton(
                tooltip: 'Add photos to this album',
                backgroundColor: PL.red,
                foregroundColor: Colors.white,
                onPressed: () => addPhotos(context, albumId: a.id),
                child: const Icon(Icons.add_photo_alternate_outlined),
              ),
        bottomNavigationBar: selecting ? actionBar(album: a) : null,
      ),
    );
  }
}
