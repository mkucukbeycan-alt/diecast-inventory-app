// Model page, read-only with an Edit button. Swipe left/right between models of the
// list it was opened from (arrow buttons on wide screens). Cost lines are shown
// here, as agreed. Wide screens get a two-column catalogue layout: photo on the
// left, specifications on the right; phones stack them.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../components.dart';
import '../net_photo.dart';
import '../format.dart';
import '../market.dart';
import '../models.dart';
import '../money.dart';
import '../theme.dart';
import '../store.dart';
import '../widgets.dart';
import 'editor.dart';
import 'gallery_sheets.dart';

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

  void go(int to) => pc.animateToPage(
    to,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    // Use the live copy so edits from another device show up.
    Item live(Item x) =>
        st.items.firstWhere((y) => y.id == x.id, orElse: () => x);
    final cur = live(widget.items[page]);
    final n = widget.items.length;
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text('Collection', style: PL.heading(20)),
            if (n > 1) ...[
              const SizedBox(width: 10),
              Text(
                '${page + 1} of $n',
                style: const TextStyle(fontSize: 13, color: PL.muted),
              ),
            ],
          ],
        ),
        actions: [
          if (wide && n > 1) ...[
            IconButton(
              tooltip: 'Previous model',
              icon: const Icon(Icons.chevron_left),
              onPressed: page > 0 ? () => go(page - 1) : null,
            ),
            IconButton(
              tooltip: 'Next model',
              icon: const Icon(Icons.chevron_right),
              onPressed: page < n - 1 ? () => go(page + 1) : null,
            ),
            const SizedBox(width: 8),
          ],
          if (wide)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                onPressed: () => EditorPage.edit(context, cur),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            )
          else
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => EditorPage.edit(context, cur),
            ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'dup') EditorPage.duplicateOf(context, cur);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'dup',
                child: ListTile(
                  leading: Icon(Icons.copy_outlined),
                  title: Text('Duplicate'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: PageView.builder(
        controller: pc,
        itemCount: n,
        onPageChanged: (i) => setState(() => page = i),
        itemBuilder: (_, i) => _DetailBody(item: live(widget.items[i])),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final Item item;
  const _DetailBody({required this.item});

  void openPhoto(BuildContext context) {
    final url = item.imgUrl.isNotEmpty ? item.imgUrl : item.thumbUrl;
    if (url.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullPhoto(
          url,
          title: item.title.isNotEmpty ? item.title : item.detay,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final it = item;
    final c = st.money.calc(it);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= wideBreakpoint;
        final pad = wide ? 24.0 : 12.0;
        final gap = wide ? 20.0 : 12.0;
        final info = _Info(item: it, wide: wide);
        final hero = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 54,
                    child: _withGalleryButton(
                      it,
                      ModelPhotoPanel(
                        item: it,
                        height: ((box.maxWidth - 2 * pad) * .54 * .72).clamp(
                          300.0,
                          460.0,
                        ),
                        onOpen: it.hasPicture ? () => openPhoto(context) : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(flex: 46, child: info),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _withGalleryButton(
                    it,
                    ModelPhotoPanel(
                      item: it,
                      height: ((box.maxWidth - 2 * pad) * .75).clamp(
                        180.0,
                        300.0,
                      ),
                      onOpen: it.hasPicture ? () => openPhoto(context) : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  info,
                ],
              );
        return ListView(
          padding: EdgeInsets.fromLTRB(pad, wide ? 20 : 12, pad, 32),
          children: [
            hero,
            SizedBox(height: gap + 4),
            _Finance(item: it, c: c, wide: wide),
            if (it.durum != 'Satış Kaydı' && !it.isSold) ...[
              SizedBox(height: gap),
              _MarketBox(item: it),
            ],
            if (it.note.isNotEmpty) ...[
              SizedBox(height: gap),
              SectionCard(
                title: 'Notes',
                child: SelectableText(
                  it.note,
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The model photo with an "Add to Gallery" button on it.
Widget _withGalleryButton(Item it, Widget panel) => it.hasPicture
    ? Stack(
        children: [
          panel,
          Positioned(left: 10, bottom: 10, child: AddToGalleryButton(item: it)),
        ],
      )
    : panel;

/// Name, status and the specification list.
class _Info extends StatelessWidget {
  final Item item;
  final bool wide;
  const _Info({required this.item, required this.wide});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final it = item;
    final catColor = PL.forCat(st.catPos(it.sheet));
    final title = it.title.isNotEmpty ? it.title : it.detay;
    final sub = it.title.isNotEmpty ? it.detay : '';
    // Brand and model are the heading, so they are not repeated below.
    final specs = <Widget>[
      SpecRow(
        'Maker',
        it.uretici.isEmpty ? 'Not recorded' : it.uretici,
        muted: it.uretici.isEmpty,
      ),
      SpecRow(
        'SKU',
        it.sku.isEmpty ? 'Not recorded' : it.sku,
        muted: it.sku.isEmpty,
      ),
      if (it.seri.isNotEmpty) SpecRow('Series / type', it.seri),
      if (it.olcek.isNotEmpty) SpecRow('Scale', scaleText(it.olcek)),
      if (it.malzeme.isNotEmpty) SpecRow('Material', it.malzeme),
      if (it.renk.isNotEmpty) SpecRow('Colour', it.renk),
      SpecRow(
        it.durum == 'Ön Sipariş' ? 'Paid' : 'Purchased',
        it.tarih.isEmpty ? 'Not recorded' : fmtD(it.tarih),
        muted: it.tarih.isEmpty,
      ),
      if (it.isSold && it.satisTarih.isNotEmpty)
        SpecRow('Sold', fmtD(it.satisTarih)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            st.catLabel(it.sheet),
            if (it.no.isNotEmpty) 'No ${it.no}',
          ].join('  ·  ').toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: catColor,
          ),
        ),
        const SizedBox(height: 6),
        SelectableText(
          title.isEmpty ? '—' : title.toUpperCase(),
          style: PL.display(wide ? 34 : 28).copyWith(height: 1.05),
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(
            sub,
            style: const TextStyle(fontSize: 15, color: PL.muted, height: 1.35),
          ),
        ],
        const SizedBox(height: 12),
        StatusChip(it.durum, large: true),
        SizedBox(height: wide ? 18 : 12),
        SeenInGallery(item: it),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          decoration: BoxDecoration(
            color: PL.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PL.border),
          ),
          child: Column(children: specs),
        ),
      ],
    );
  }
}

/// Headline cost figures, the full breakdown and the sale, all from
/// [Money.calc]; nothing is calculated here.
class _Finance extends StatelessWidget {
  final Item item;
  final Cost c;
  final bool wide;
  const _Finance({required this.item, required this.c, required this.wide});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final it = item;
    final amount = it.tutar == null
        ? '–'
        : '${nf(it.tutar, it.tutar! % 1 == 0 ? 0 : 2)} ${it.pb}';
    final has = c.usd != null;
    final tiles = [
      FinanceTile(
        label: 'Purchase price',
        value: amount,
        sub: [
          if (it.tarih.isNotEmpty) fmtD(it.tarih) else 'No date',
          if (it.tutarF.isNotEmpty) it.tutarF,
        ].join(' · '),
        accent: PL.text.withValues(alpha: .5),
      ),
      FinanceTile(
        label: 'USD-based today',
        value: has ? tl(c.bUsd) : '–',
        sub: has ? 'Cost ${usd2(c.usd)} at today\'s rate' : null,
        accent: PL.blue,
      ),
      FinanceTile(
        label: 'TL-based today',
        value: has ? tl(c.bTl) : '–',
        sub: has ? 'Spent ${tl(c.harc)} + deposit interest' : null,
        accent: PL.green,
      ),
      if (!it.isSold)
        FinanceTile(
          label: 'Minimum asking',
          value: c.min == null ? '–' : tl(c.min),
          sub: 'Cost-based floor, not a market price',
          accent: PL.yellow,
        ),
    ];
    String? profitTl;
    double? profitUsd;
    if (c.saleUsd != null && c.usd != null) {
      profitUsd = c.saleUsd! - c.usd!;
      profitTl = tl(c.saleTl! - c.harc! - (c.mev ?? 0));
    }
    return SectionCard(
      title: 'Financial record',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TileGrid(perRow: wide ? tiles.length : 2, children: tiles),
          if (it.isSold) ...[
            const SizedBox(height: 14),
            Text('SALE', style: PL.heading(16)),
            const SizedBox(height: 2),
            if (it.satisTutar == null)
              const SpecRow(
                'Sold for',
                'not filled in yet (Edit to add)',
                muted: true,
              )
            else ...[
              SpecRow(
                'Sold for',
                '${nf(it.satisTutar, it.satisTutar! % 1 == 0 ? 0 : 2)} ${it.satisPb}',
              ),
              if (c.saleUsd != null) SpecRow('Sale USD', usd2(c.saleUsd)),
              if (profitUsd != null)
                SpecRow(
                  'Profit',
                  '${usd2(profitUsd)}  ($profitTl after interest)',
                  valueColor: profitUsd >= 0
                      ? PL.green
                      : const Color(0xFFFF6B6B),
                ),
            ],
          ],
          const SizedBox(height: 6),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: wide,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              iconColor: PL.muted,
              collapsedIconColor: PL.muted,
              title: const Text(
                'Calculation breakdown',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              children: [
                SpecRow(
                  'Price',
                  '$amount${it.tutarF.isNotEmpty ? '   (${it.tutarF})' : ''}',
                  labelWidth: 150,
                ),
                SpecRow(
                  'Purchase date',
                  it.tarih.isEmpty ? '–' : fmtD(it.tarih),
                  labelWidth: 150,
                ),
                if (has) ...[
                  SpecRow('Holding period', '${c.gun} days', labelWidth: 150),
                  SpecRow('Cost USD', usd2(c.usd), labelWidth: 150),
                  SpecRow('Spent TL', tl(c.harc), labelWidth: 150),
                  SpecRow('Deposit TL', tl(c.mev), labelWidth: 150),
                  if (c.mevUsd != null && c.mevUsd! > 0)
                    SpecRow('Deposit USD', usd2(c.mevUsd), labelWidth: 150),
                  SpecRow('Today USD based', tl(c.bUsd), labelWidth: 150),
                  SpecRow('Today TL based', tl(c.bTl), labelWidth: 150),
                  if (c.min != null)
                    SpecRow('Minimum asking', tl(c.min), labelWidth: 150),
                ] else
                  const SpecRow(
                    'Costs',
                    'Need a price, a date and exchange rates',
                    muted: true,
                    labelWidth: 150,
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Deposit returns use ${st.settings.interestLabel}, '
                    'less ${(st.settings.stopaj * 100).toStringAsFixed(0)}% stopaj.',
                    style: const TextStyle(fontSize: 12, color: PL.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen photo with pinch and double-tap zoom. The original file is
/// shown as stored; nothing is cropped or resized.
class _FullPhoto extends StatefulWidget {
  final String url;
  final String title;
  const _FullPhoto(this.url, {this.title = ''});
  @override
  State<_FullPhoto> createState() => _FullPhotoState();
}

class _FullPhotoState extends State<_FullPhoto> {
  final tc = TransformationController();
  TapDownDetails? tap;

  void toggleZoom() {
    if (tc.value.getMaxScaleOnAxis() > 1.01) {
      tc.value = Matrix4.identity();
    } else {
      final p = tap?.localPosition ?? Offset.zero;
      tc.value = Matrix4.identity()
        ..translateByDouble(-p.dx * 1.5, -p.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(
        widget.title,
        style: PL.heading(18),
        overflow: TextOverflow.ellipsis,
      ),
    ),
    body: GestureDetector(
      onDoubleTapDown: (d) => tap = d,
      onDoubleTap: toggleZoom,
      child: InteractiveViewer(
        transformationController: tc,
        maxScale: 6,
        child: SizedBox.expand(
          child: NetPhoto(imageUrl: widget.url, fit: BoxFit.contain),
        ),
      ),
    ),
  );
}

/// Market research: saved estimate from sold listings, "Check now" and the
/// store search buttons. This is market evidence, kept apart from the
/// cost-based minimum asking price above.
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
    const small = TextStyle(fontSize: 12, color: PL.muted);
    return SectionCard(
      title: 'Market research',
      subtitle: 'Sold listings and store searches',
      trailing: st.geminiKey.isNotEmpty && !kIsWeb
          ? TextButton.icon(
              onPressed: busy ? null : () => check(st),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(
                busy ? 'Checking…' : (m == null ? 'Check now' : 'Check again'),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m != null) ...[
            if (m['ebay'] != null)
              SpecRow('eBay sold', range(m['ebay'], usdTl)),
            if (m['yahoo'] != null)
              SpecRow('Yahoo JP sold', range(m['yahoo'], (v) => '¥${nf(v)}')),
            if (m['ebay'] == null && m['yahoo'] == null)
              const Text('No matching sold listings found.'),
            const SizedBox(height: 6),
            Text(
              [
                'Checked ${fmtD('${m['date'] ?? ''}')}',
                if ('${m['note'] ?? ''}'.isNotEmpty) '${m['note']}',
              ].join(' · '),
              style: small,
            ),
            const SizedBox(height: 10),
          ] else if (st.geminiKey.isEmpty) ...[
            const Text(
              'Add a Gemini key under More to get an estimate; the searches below work without it.',
              style: small,
            ),
            const SizedBox(height: 10),
          ],
          if (err != null) ...[
            Text(err!, style: const TextStyle(color: Color(0xFFFF6B6B))),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, url) in marketLinks(widget.item))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PL.text,
                    side: const BorderSide(color: PL.border),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: Text(label, style: const TextStyle(fontSize: 13)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
