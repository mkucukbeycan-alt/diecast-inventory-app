// Opening screen, Pit Lane look: counts and breakdowns only, no money.
import 'package:material_ui/material_ui.dart';

import '../components.dart';
import '../net_photo.dart';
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
    var unset = 0;
    for (final it in own) {
      final v = filterValue(st, it, key);
      // Models with this field empty go into "others", not a line of their own.
      if (v.isEmpty) {
        unset++;
        continue;
      }
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final rows = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shown = rows.take(top).toList();
    final rest = rows.skip(top).fold<int>(0, (a, r) => a + r.value) + unset;
    final restKinds = rows.length > top ? rows.length - top : 0;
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

    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    Widget bar(String label, int c, Color color, bool tappable) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: wide ? 220 : 128,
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

    final last30 = own.where((x) => x.tarih.compareTo(m30) >= 0).length;

    Widget stat(int v, String label, Color color, VoidCallback onTap) =>
        Expanded(
          child: Material(
            color: PL.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: PL.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nf(v),
                      style: PL.display(wide ? 34 : 30, color: color),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 12.5, color: PL.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    Widget sectionHead(String title, Widget? trailing) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: PL.heading(wide ? 22 : 20))),
          ?trailing,
        ],
      ),
    );

    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, wide ? 14 : 10, 20, 0),
            child: const CheckeredStrip(cell: 5),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                                  style: PL.display(wide ? 36 : 32),
                                ),
                                TextSpan(
                                  text: 'GARAGE',
                                  style: PL.display(
                                    wide ? 36 : 32,
                                    color: PL.red,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (fx != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'FX ${fmtD(fx.date)} · \$ ${nf(fx.usd, 2)} · € ${nf(fx.eur, 2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: PL.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search',
                      iconSize: 26,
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
                _Banner(
                  count: n,
                  last30: last30,
                  height: wide ? 170 : 150,
                  onOpen: () => widget.onOpenModels(chip: 'elde'),
                  onRecent: () =>
                      widget.onOpenModels(chip: 'elde', sort: 'new'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    stat(
                      by('Satılacak'),
                      'For sale',
                      PL.yellow,
                      () => widget.onOpenModels(chip: 'satilacak'),
                    ),
                    const SizedBox(width: 8),
                    stat(
                      by('Sarp Koleksiyon'),
                      "Sarp's",
                      PL.green,
                      () => widget.onOpenModels(chip: 'sarp'),
                    ),
                    const SizedBox(width: 8),
                    stat(
                      by('Ön Sipariş'),
                      'Pre-orders',
                      PL.purple,
                      () => widget.onOpenModels(chip: 'onsiparis'),
                    ),
                    const SizedBox(width: 8),
                    stat(
                      by('Yolda'),
                      'In transit',
                      PL.blue,
                      () => widget.onOpenModels(chip: 'yolda'),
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
                if (latest.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  sectionHead(
                    'FRESH IN THE GARAGE',
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: PL.muted),
                      onPressed: () =>
                          widget.onOpenModels(chip: 'elde', sort: 'new'),
                      child: const Text('View all ›'),
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, box) {
                      // Two cards per screen on a phone, fixed-size cards on
                      // a wide screen.
                      final w = wide ? 210.0 : (box.maxWidth - 10) / 2;
                      return SizedBox(
                        height: w * .75 + 70,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: latest.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, i) => _FreshCard(
                            item: latest[i],
                            all: latest,
                            width: w,
                          ),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 22),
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
                    true,
                  ),
                if (rest > 0)
                  bar(
                    restKinds > 0 ? '$restKinds others' : 'Others',
                    rest,
                    PL.muted,
                    false,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Models in hand" banner: the count on a red panel, the Porsche
/// silhouette on black beside it. Tapping opens the collection.
class _Banner extends StatelessWidget {
  final int count, last30;
  final double height;
  final VoidCallback onOpen, onRecent;
  const _Banner({
    required this.count,
    required this.last30,
    required this.height,
    required this.onOpen,
    required this.onRecent,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PL.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PL.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: height > 160 ? 34 : 52,
                child: Container(
                  color: PL.red,
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(nf(count), style: PL.display(60)),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'MODELS IN HAND',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      if (last30 > 0) ...[
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: onRecent,
                          child: Text(
                            '+${nf(last30)} in the last 30 days',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: .85),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(width: 3, color: PL.redDark),
              Expanded(
                flex: height > 160 ? 66 : 48,
                child: Container(
                  color: Colors.black,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: CarArt(width: height * 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FreshCard extends StatelessWidget {
  final Item item;
  final List<Item> all;
  final double width;
  const _FreshCard({
    required this.item,
    required this.all,
    required this.width,
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    // The card is larger than a list thumbnail, so use the full photo.
    final url = item.imgUrl.isNotEmpty ? item.imgUrl : item.thumbUrl;
    final pos = st.cats.indexWhere((c) => c.id == item.sheet);
    final title = item.title.isNotEmpty ? item.title : item.detay;
    return SizedBox(
      width: width,
      child: Material(
        color: PL.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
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
                height: width * .75,
                child: url.isEmpty
                    ? Container(
                        color: PL.surface2,
                        alignment: Alignment.center,
                        child: Text(
                          scaleText(item.olcek),
                          style: PL.display(22, color: PL.muted),
                        ),
                      )
                    : ColoredBox(
                        color: Colors.white,
                        child: NetPhoto(imageUrl: url, fit: BoxFit.contain),
                      ),
              ),
              Container(height: 2, color: PL.forCat(pos)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        item.uretici,
                        scaleText(item.olcek),
                      ].where((x) => x.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: PL.muted),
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
