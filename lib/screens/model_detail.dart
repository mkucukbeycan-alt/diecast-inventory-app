// Model page, read-only with an Edit button. Swipe left/right between models of the
// list it was opened from. Cost lines are shown here, as agreed.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../widgets.dart';
import 'editor.dart';

class ModelDetailPage extends StatefulWidget {
  final List<Item> items;
  final Item initial;
  const ModelDetailPage({
    super.key,
    required this.items,
    required this.initial,
  });
  @override
  State<ModelDetailPage> createState() => _ModelDetailPageState();
}

class _ModelDetailPageState extends State<ModelDetailPage> {
  late final int start = widget.items
      .indexWhere((x) => x.id == widget.initial.id)
      .clamp(0, widget.items.length - 1);
  late final PageController pc = PageController(initialPage: start);
  late int page = start;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    // Use the live copy so edits from another device show up.
    Item live(Item x) =>
        st.items.firstWhere((y) => y.id == x.id, orElse: () => x);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.items.length > 1
              ? '${page + 1} of ${widget.items.length}'
              : 'Model',
        ),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => EditorPage.edit(context, live(widget.items[page])),
          ),
        ],
      ),
      body: PageView.builder(
        controller: pc,
        itemCount: widget.items.length,
        onPageChanged: (i) => setState(() => page = i),
        itemBuilder: (_, i) => _DetailBody(item: live(widget.items[i])),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final Item item;
  const _DetailBody({required this.item});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final it = item;
    final c = st.money.calc(it);
    Widget line(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(k, style: t.bodyMedium?.copyWith(color: cs.outline)),
          ),
          Expanded(child: SelectableText(v, style: t.bodyMedium)),
        ],
      ),
    );
    final url = it.imgUrl.isNotEmpty ? it.imgUrl : it.thumbUrl;
    final amount = it.tutar == null
        ? '–'
        : '${nf(it.tutar, it.tutar! % 1 == 0 ? 0 : 2)} ${it.pb}${it.tutarF.isNotEmpty ? '   (${it.tutarF})' : ''}';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (url.isNotEmpty)
          GestureDetector(
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => _FullPhoto(url))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                  placeholder: (_, _) =>
                      const Center(child: CircularProgressIndicator()),
                  errorWidget: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          st.catLabel(it.sheet) + (it.no.isNotEmpty ? '  ·  No ${it.no}' : ''),
          style: t.labelMedium?.copyWith(color: cs.primary),
        ),
        Text(it.title.isNotEmpty ? it.title : it.detay, style: t.headlineSmall),
        if (it.title.isNotEmpty && it.detay.isNotEmpty)
          Text(it.detay, style: t.bodyLarge),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: StatusChip(it.durum)),
        const SizedBox(height: 12),
        for (final f in itemFields)
          if (it.s(f[0]).isNotEmpty && f[0] != 'detay') line(f[1], it.s(f[0])),
        if (it.note.isNotEmpty) line('Note', it.note),
        const Divider(height: 28),
        Text('Cost', style: t.titleMedium),
        const SizedBox(height: 4),
        line('Price', amount),
        line('Date', it.tarih.isEmpty ? '–' : fmtD(it.tarih)),
        if (c.usd != null) ...[
          line('Cost USD', usd2(c.usd)),
          line('Spent TL', tl(c.harc)),
          line('Deposit TL', '${tl(c.mev)}  (${c.gun} days)'),
          line('Today USD based', tl(c.bUsd)),
          line('Today TL based', tl(c.bTl)),
          if (c.min != null) line('Minimum asking', tl(c.min)),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _FullPhoto extends StatelessWidget {
  final String url;
  const _FullPhoto(this.url);
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
    ),
    body: InteractiveViewer(
      maxScale: 6,
      child: Center(
        child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
      ),
    ),
  );
}
