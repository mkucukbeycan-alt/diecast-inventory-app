// Model page, read-only with an Edit button. Swipe left/right between models of the
// list it was opened from. Cost lines are shown here, as agreed.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../format.dart';
import '../market.dart';
import '../models.dart';
import '../money.dart';
import '../theme.dart';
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
            tooltip: 'Duplicate',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () =>
                EditorPage.duplicateOf(context, live(widget.items[page])),
          ),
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
                  imageRenderMethodForWeb: ImageRenderMethodForWeb.HtmlImage,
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
        if (it.isSold) ...[
          const SizedBox(height: 8),
          Text('Sale', style: t.titleMedium),
          const SizedBox(height: 4),
          if (it.satisTutar == null)
            line('Sold for', 'not filled in yet (Edit to add)')
          else ...[
            line(
              'Sold for',
              '${nf(it.satisTutar, it.satisTutar! % 1 == 0 ? 0 : 2)} ${it.satisPb}',
            ),
            line(
              'Sale date',
              it.satisTarih.isEmpty ? '–' : fmtD(it.satisTarih),
            ),
            if (c.saleUsd != null) line('Sale USD', usd2(c.saleUsd)),
            if (c.saleUsd != null && c.usd != null)
              line(
                'Profit',
                '${usd2(c.saleUsd! - c.usd!)}  (${tl(c.saleTl! - c.harc! - (c.mev ?? 0))} after interest)',
              ),
          ],
        ],
        if (it.durum != 'Satış Kaydı' && !it.isSold) ...[
          const Divider(height: 28),
          _MarketBox(item: it),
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
        child: CachedNetworkImage(
          imageRenderMethodForWeb: ImageRenderMethodForWeb.HtmlImage,
          imageUrl: url,
          fit: BoxFit.contain,
        ),
      ),
    ),
  );
}

/// Market price: saved estimate, "Check now" and store search buttons.
class _MarketBox extends StatefulWidget {
  final Item item;
  const _MarketBox({required this.item});
  @override
  State<_MarketBox> createState() => _MarketBoxState();
}

class _MarketBoxState extends State<_MarketBox> {
  bool busy = false;
  String? err;

  Future<void> check(Store st) async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final r = await checkMarket(st.geminiKey, widget.item, todayStr());
      st.saveMarket(widget.item.id, r.data);
    } catch (e) {
      if (mounted) {
        setState(() => err = e is FormatException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final p = widget.item.raw['piyasa'];
    final m = p is Map ? p : null;
    String range(Object? v, String Function(num) f) {
      if (v is! Map) return '';
      final lo = v['low'], hi = v['high'], ty = v['typical'], n = v['n'];
      return [
        if (ty is num) 'about ${f(ty)}',
        if (lo is num && hi is num) '(${f(lo)} – ${f(hi)})',
        if (n is num) '· $n sold',
      ].join(' ');
    }

    final cur = st.money.current;
    String usdTl(num v) =>
        cur == null ? usd(v) : '${usd(v)} ≈ ${tl(v * cur.usd)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Market price', style: t.titleMedium)),
            if (st.geminiKey.isNotEmpty && !kIsWeb)
              TextButton.icon(
                onPressed: busy ? null : () => check(st),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(
                  busy
                      ? 'Checking…'
                      : (m == null ? 'Check now' : 'Check again'),
                ),
              ),
          ],
        ),
        if (m != null) ...[
          if (m['ebay'] != null) Text('eBay sold: ${range(m['ebay'], usdTl)}'),
          if (m['yahoo'] != null)
            Text('Yahoo JP sold: ${range(m['yahoo'], (v) => '¥${nf(v)}')}'),
          if (m['ebay'] == null && m['yahoo'] == null)
            const Text('No matching sold listings found.'),
          Text(
            [
              'Checked ${fmtD('${m['date'] ?? ''}')}',
              if ('${m['note'] ?? ''}'.isNotEmpty) '${m['note']}',
            ].join(' · '),
            style: t.bodySmall?.copyWith(color: PL.muted),
          ),
        ] else if (st.geminiKey.isEmpty)
          Text(
            'Add a Gemini key under More to get an estimate; the searches below work without it.',
            style: t.bodySmall?.copyWith(color: PL.muted),
          ),
        if (err != null)
          Text(err!, style: const TextStyle(color: Color(0xFFFF6B6B))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (label, url) in marketLinks(widget.item))
              ActionChip(
                label: Text(label),
                avatar: const Icon(Icons.open_in_new, size: 16),
                onPressed: () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
