// Full-screen Gallery viewer: swipe between photos, pinch or double-tap to
// zoom, rotate for landscape. Shows the one-line caption and the models
// linked to the photo. Tap the photo to hide or show the controls.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../gallery.dart';
import '../net_photo.dart';
import '../store.dart';
import '../theme.dart';
import 'gallery_sheets.dart';

class GalleryViewer extends StatefulWidget {
  /// Photo ids in browsing order.
  final List<String> ids;
  final int index;

  /// Set when browsing inside an album: Delete becomes Remove from album.
  final String? albumId;
  const GalleryViewer({
    super.key,
    required this.ids,
    required this.index,
    this.albumId,
  });

  @override
  State<GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<GalleryViewer> {
  late final PageController pc = PageController(initialPage: widget.index);
  late List<String> ids = List.of(widget.ids);
  late int page = widget.index;
  bool chrome = true;
  bool zoomed = false;
  final focus = FocusNode();

  void go(int to) => pc.animateToPage(
    to,
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    focus.dispose();
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final g = st.gallery;
    // Drop photos deleted meanwhile (here or on another device).
    ids = ids.where((id) => g.photo(id) != null).toList();
    if (ids.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return const Scaffold(backgroundColor: Colors.black);
    }
    if (page >= ids.length) page = ids.length - 1;
    final p = g.photo(ids[page])!;
    final album = widget.albumId == null ? null : g.album(widget.albumId!);
    final size = MediaQuery.sizeOf(context);
    final land = size.width > size.height;
    final wide = size.width >= 800;

    final tools = <(IconData, String, VoidCallback, Color?)>[
      (Icons.notes, 'Caption', () => editCaption(context, p), null),
      if (!kIsWeb)
        (Icons.crop_rotate, 'Crop', () => cropGalleryPhoto(context, p), null),
      (
        Icons.photo_album_outlined,
        'Albums',
        () => addToAlbumSheet(context, [p.id]),
        null,
      ),
      (
        Icons.link,
        'Models',
        () => linkPhotoModels(context, p.id, albumId: album?.id),
        null,
      ),
      if (album != null)
        (
          Icons.remove_circle_outline,
          'Remove',
          () => confirmRemove(context, [p], album),
          const Color(0xFFFF8A8A),
        )
      else
        (
          Icons.delete_outline,
          'Delete',
          () => confirmDelete(context, [p]),
          const Color(0xFFFF8A8A),
        ),
    ];

    final top = Container(
      padding: EdgeInsets.fromLTRB(
        8,
        MediaQuery.paddingOf(context).top + 6,
        8,
        28,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xC0000000), Color(0x00000000)],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  album?.name ?? 'All photos',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${page + 1} of ${ids.length}',
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
              ],
            ),
          ),
          if (land)
            for (final t in tools)
              IconButton(
                tooltip: t.$2,
                icon: Icon(t.$1, color: t.$4),
                onPressed: t.$3,
              ),
          if (album != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (v) {
                if (v == 'cover') {
                  g.setCover(album.id, p.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Set as the album cover')),
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'cover',
                  child: Text('Use as album cover'),
                ),
              ],
            ),
        ],
      ),
    );

    final linked = [for (final id in p.models) ?itemById(st, id)];
    final meta = [
      p.taken > 0
          ? 'Taken ${fmtD(_ymd(p.whenAt))}'
          : 'Added ${fmtD(_ymd(p.addedAt))}',
      if (p.isModelPhoto) 'Model photo',
      if (p.albums.isNotEmpty)
        'in ${p.albums.length} album${p.albums.length == 1 ? '' : 's'}',
    ].join(' · ');
    final bottom = Container(
      padding: EdgeInsets.fromLTRB(
        18,
        48,
        18,
        MediaQuery.paddingOf(context).bottom + (land ? 10 : 6),
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          stops: [0, .6, 1],
          colors: [Color(0xE6000000), Color(0xB0000000), Color(0x00000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => editCaption(context, p),
            child: Text(
              p.caption.isEmpty ? 'Add a caption…' : p.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p.caption.isEmpty
                  ? const TextStyle(
                      fontSize: 16,
                      color: Colors.white54,
                      fontStyle: FontStyle.italic,
                    )
                  : const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            meta,
            style: const TextStyle(fontSize: 12.5, color: Colors.white60),
          ),
          if (linked.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final it in linked)
                  ModelChip(it, onTap: () => openModel(context, it)),
              ],
            ),
          ],
          if (!land) ...[
            const SizedBox(height: 10),
            const Divider(color: Colors.white12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final t in tools)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: t.$3,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          Icon(t.$1, color: t.$4),
                          const SizedBox(height: 4),
                          Text(
                            t.$2,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: t.$4 ?? Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Theme(
      data: Theme.of(context)
          .copyWith(iconTheme: const IconThemeData(color: Colors.white)),
      child: KeyboardListener(
        focusNode: focus,
        autofocus: true,
        onKeyEvent: (e) {
          if (e is! KeyDownEvent) return;
          if (e.logicalKey == LogicalKeyboardKey.arrowRight &&
              page < ids.length - 1) {
            go(page + 1);
          } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft && page > 0) {
            go(page - 1);
          } else if (e.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.maybePop(context);
          }
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              PageView.builder(
                controller: pc,
                physics: zoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: ids.length,
                onPageChanged: (i) => setState(() {
                  page = i;
                  zoomed = false;
                }),
                itemBuilder: (_, i) => _ZoomPhoto(
                  key: ValueKey(ids[i]),
                  photo: g.photo(ids[i])!,
                  onTap: () => setState(() => chrome = !chrome),
                  onZoom: (z) {
                    if (z != zoomed) setState(() => zoomed = z);
                  },
                ),
              ),
              if (chrome) ...[
                Positioned(left: 0, right: 0, top: 0, child: top),
                Positioned(left: 0, right: 0, bottom: 0, child: bottom),
                if (wide && page > 0)
                  Positioned(
                    left: 12,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _RoundButton(
                        Icons.chevron_left,
                        () => go(page - 1),
                      ),
                    ),
                  ),
                if (wide && page < ids.length - 1)
                  Positioned(
                    right: 12,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _RoundButton(
                        Icons.chevron_right,
                        () => go(page + 1),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundButton(this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
    color: PL.bg.withValues(alpha: .6),
    shape: const CircleBorder(),
    child: IconButton(icon: Icon(icon), onPressed: onTap),
  );
}

/// One photo with pinch and double-tap zoom.
class _ZoomPhoto extends StatefulWidget {
  final GPhoto photo;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoom;
  const _ZoomPhoto({
    super.key,
    required this.photo,
    required this.onTap,
    required this.onZoom,
  });
  @override
  State<_ZoomPhoto> createState() => _ZoomPhotoState();
}

class _ZoomPhotoState extends State<_ZoomPhoto>
    with SingleTickerProviderStateMixin {
  final tc = TransformationController();
  late final AnimationController anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Animation<Matrix4>? _a;
  Offset tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    anim.addListener(() {
      if (_a != null) tc.value = _a!.value;
    });
  }

  @override
  void dispose() {
    anim.dispose();
    tc.dispose();
    super.dispose();
  }

  void _report() => widget.onZoom(tc.value.getMaxScaleOnAxis() > 1.01);

  void _toggle() {
    final zoomedIn = tc.value.getMaxScaleOnAxis() > 1.01;
    final to = zoomedIn
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(-tapAt.dx * 1.5, -tapAt.dy * 1.5, 0, 1)
            ..scaleByDouble(2.5, 2.5, 1, 1));
    _a = Matrix4Tween(
      begin: tc.value,
      end: to,
    ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut));
    anim.forward(from: 0).then((_) => _report());
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (d) => tapAt = d.localPosition,
      onDoubleTap: _toggle,
      child: InteractiveViewer(
        transformationController: tc,
        minScale: 1,
        maxScale: 6,
        onInteractionEnd: (_) => _report(),
        child: SizedBox.expand(
          child: NetPhoto(
            imageUrl: p.url,
            fit: BoxFit.contain,
            // The small grid picture shows at once while the full one loads.
            placeholder: (_, _) =>
                NetPhoto(imageUrl: p.thumbUrl, fit: BoxFit.contain),
            errorWidget: (_, _, _) => const Center(
              child: Icon(Icons.broken_image_outlined, color: PL.muted),
            ),
          ),
        ),
      ),
    );
  }
}
