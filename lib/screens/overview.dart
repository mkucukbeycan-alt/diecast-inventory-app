// Opening screen, Pit Lane look: counts and breakdowns only, no money.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:material_ui/material_ui.dart';

import '../filters.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'model_detail.dart';

typedef OpenModels = void Function({
  String? query,
  Map<String, String>? filters,
  String? chip,
  String? sort,
  bool focusSearch,
});

class OverviewPage extends StatefulWidget {
  final OpenModels onOpenModels;
  const OverviewPage({super.key, required this.onOpenModels});
  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

const _breakdowns = [
  ['sheet', 'Category', 8],
  ['olcek', 'Scale', 8],
  ['uretici', 'Maker', 10],
  ['marka', 'Brand', 12],
];

class _OverviewPageState extends State<OverviewPage> {
  String hk = 'sheet';

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    if (!st.itemsLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final own = st.items.where((x) => x.isInHand).toList();
    final n = own.length;
    int by(String d) => st.items.where((x) => x.durum == d).length;
    final m30 = todayMinus(30);
    final fx = st.money.current;

    final b = _breakdowns.firstWhere((x) => x[0] == hk);
    final key = b[0] as String, top = b[2] as int;
    final counts = <String, int>{};
    for (final it in own) {
      final v = filterValue(st, it, key);
      final k = v.isEmpty ? 'Not set' : v;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final rows = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shown = rows.take(top).toList();
    final rest = rows.skip(top).fold<int>(0, (a, r) => a + r.value);
    final mx = [
      ...shown.map((r) => r.value),
      rest,
    ].fold<int>(1, (a, v) => v > a ? v : a);

    Color barColor(String label, int i) {
      if (key == 'sheet') {
        final pos = st.cats.indexWhere((c) => c.label == label);
        return PL.forCat(pos);
      }
      return PL.series(i);
    }

    final recent = own.toList()
      ..sort((a, b) {
        final c = b.tarih.compareTo(a.tarih);
        return c != 0 ? c : b.ord.compareTo(a.ord);
      });
    final latest = recent.take(8).toList();

    Widget bar(String label, int c, Color color, bool tappable) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 128,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Stack(
                  children: [
                    Container(height: 10, color: PL.border),
                    FractionallySizedBox(
                      widthFactor: c / mx,
                      child: Container(height: 10, color: color),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$c',
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
      if (!tappable) return row;
      return InkWell(
        onTap: () => widget.onOpenModels(filters: {key: label}, chip: 'elde'),
        child: row,
      );
    }

    Widget stat(int v, String label, Color color, VoidCallback onTap) =>
        Expanded(
          child: Material(
            color: PL.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: PL.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nf(v), style: PL.display(30, color: color)),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 12, color: PL.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const CheckeredStrip(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'DIECAST ',
                                  style: PL.display(34),
                                ),
                                TextSpan(
                                  text: 'GARAGE',
                                  style: PL.display(34, color: PL.red),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (fx != null)
                            Text(
                              'FX ${fmtD(fx.date)} · \$ ${nf(fx.usd, 2)} · € ${nf(fx.eur, 2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: PL.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'Search',
                      style: IconButton.styleFrom(
                        side: const BorderSide(color: PL.border),
                        backgroundColor: PL.surface,
                      ),
                      icon: const Icon(Icons.search),
                      onPressed: () => widget.onOpenModels(
                        query: '',
                        chip: 'elde',
                        focusSearch: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => widget.onOpenModels(chip: 'elde'),
                  child: HeroBand(
                    child: Stack(
                      children: [
                        const Positioned(
                          right: -14,
                          bottom: 10,
                          child: CarArt(width: 275),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(nf(n), style: PL.display(64)),
                              const SizedBox(height: 4),
                              const Text(
                                'MODELS IN HAND',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    stat(
                      by('Satılacak'),
                      'for sale',
                      PL.yellow,
                      () => widget.onOpenModels(chip: 'satilacak'),
                    ),
                    const SizedBox(width: 10),
                    stat(
                      by('Sarp Koleksiyon'),
                      "Sarp's",
                      PL.green,
                      () => widget.onOpenModels(chip: 'sarp'),
                    ),
                    const SizedBox(width: 10),
                    if (by('Ön Sipariş') > 0) ...[
                      stat(
                        by('Ön Sipariş'),
                        'pre-ordered',
                        const Color(0xFFF48FB1),
                        () => widget.onOpenModels(chip: 'onsiparis'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (by('Yolda') > 0) ...[
                      stat(
                        by('Yolda'),
                        'on the way',
                        const Color(0xFF4DD0E1),
                        () => widget.onOpenModels(chip: 'yolda'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    stat(
                      own.where((x) => x.tarih.compareTo(m30) >= 0).length,
                      'last 30 days',
                      PL.blue,
                      () => widget.onOpenModels(chip: 'elde', sort: 'new'),
                    ),
                  ],
                ),
                if (n == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No models yet. Import your data from More → Import data.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: PL.muted),
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'GRID BY ${(b[1] as String).toUpperCase()}',
                        style: PL.heading(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final x in _breakdowns)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(x[1] as String),
                            selected: hk == x[0],
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              color: hk == x[0] ? Colors.white : PL.text,
                              fontSize: 13,
                            ),
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setState(() => hk = x[0] as String),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < shown.length; i++)
                  bar(
                    shown[i].key,
                    shown[i].value,
                    barColor(shown[i].key, i),
                    shown[i].key != 'Not set',
                  ),
                if (rest > 0)
                  bar('${rows.length - top} others', rest, PL.muted, false),
                const SizedBox(height: 20),
                Text('FRESH IN THE GARAGE', style: PL.heading()),
                const SizedBox(height: 8),
                SizedBox(
                  height: 172,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: latest.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) =>
                        _FreshCard(item: latest[i], all: latest),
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

class _FreshCard extends StatelessWidget {
  final Item item;
  final List<Item> all;
  const _FreshCard({required this.item, required this.all});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final url = item.thumbUrl.isNotEmpty ? item.thumbUrl : item.imgUrl;
    final pos = st.cats.indexWhere((c) => c.id == item.sheet);
    return SizedBox(
      width: 150,
      child: Material(
        color: PL.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: PL.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => StoreScope(
                store: st,
                child: ModelDetailPage(items: all, initial: item),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 96,
                child: url.isEmpty
                    ? Container(
                        color: PL.border,
                        alignment: Alignment.center,
                        child: Text(
                          item.scaleShort,
                          style: PL.display(22, color: PL.muted),
                        ),
                      )
                    : CachedNetworkImage(
                        imageRenderMethodForWeb:
                            ImageRenderMethodForWeb.HtmlImage,
                        imageUrl: url,
                        fit: BoxFit.cover,
                      ),
              ),
              Container(height: 3, color: PL.forCat(pos)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title.isNotEmpty ? item.title : item.detay,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        item.uretici,
                        item.scaleShort,
                      ].where((x) => x.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: PL.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String todayMinus(int days) {
  final d = DateTime.now().subtract(Duration(days: days));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
