// Opening screen: counts and breakdowns only, no money (as agreed).
import 'package:material_ui/material_ui.dart';

import '../filters.dart';
import '../format.dart';
import '../store.dart';
import '../widgets.dart';

typedef OpenModels = void Function({String? query, Map<String, String>? filters, String? chip, String? sort});

class OverviewPage extends StatefulWidget {
  final OpenModels onOpenModels;
  const OverviewPage({super.key, required this.onOpenModels});
  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

const _breakdowns = [
  ['olcek', 'Scale', 8],
  ['sheet', 'Category', 8],
  ['uretici', 'Maker', 10],
  ['marka', 'Brand', 12],
];

class _OverviewPageState extends State<OverviewPage> {
  String hk = 'olcek';
  final search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    if (!st.itemsLoaded) return const Center(child: CircularProgressIndicator());
    final own = st.items.where((x) => x.isInHand).toList();
    final n = own.length;
    int by(String d) => st.items.where((x) => x.durum == d).length;
    final m30 = todayMinus(30);
    final tiles = [
      [n, 'in hand', 'elde', 'ord'],
      [by('Satılacak'), 'for sale', 'satilacak', 'ord'],
      [by('Sarp Koleksiyon'), "in Sarp's collection", 'sarp', 'ord'],
      [own.where((x) => x.tarih.compareTo(m30) >= 0).length, 'bought in the last 30 days', 'elde', 'new'],
    ];

    final b = _breakdowns.firstWhere((x) => x[0] == hk);
    final key = b[0] as String, top = b[2] as int;
    final counts = <String, int>{};
    for (final it in own) {
      final v = filterValue(st, it, key);
      counts[v.isEmpty ? 'Not set' : v] = (counts[v.isEmpty ? 'Not set' : v] ?? 0) + 1;
    }
    final rows = counts.entries.toList()
      ..sort((a, b) => key == 'sheet'
          ? compareFilterValues(st, 'sheet', a.key, b.key)
          : b.value.compareTo(a.value));
    final shown = rows.take(top).toList();
    final rest = rows.skip(top).fold<int>(0, (a, r) => a + r.value);
    final mx = [...shown.map((r) => r.value), rest].fold<int>(1, (a, v) => v > a ? v : a);

    final recent = own.toList()
      ..sort((a, b) {
        final c = b.tarih.compareTo(a.tarih);
        return c != 0 ? c : b.ord.compareTo(a.ord);
      });

    Widget bar(String label, int c, bool tappable) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          SizedBox(width: 120, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: c / mx,
                minHeight: 12,
                backgroundColor: cs.surfaceContainerHighest,
              ),
            ),
          ),
          SizedBox(width: 44, child: Text('$c', textAlign: TextAlign.right, style: t.titleSmall)),
          SizedBox(
              width: 40,
              child: Text('${(c / (n == 0 ? 1 : n) * 100).round()}%',
                  textAlign: TextAlign.right, style: t.bodySmall?.copyWith(color: cs.outline))),
        ]),
      );
      if (!tappable) return row;
      return InkWell(onTap: () => widget.onOpenModels(filters: {key: label}, chip: 'elde'), child: row);
    }

    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Text('Diecast Inventory', style: t.titleLarge),
        if (st.money.current != null)
          Text(
            'FX ${fmtD(st.money.current!.date)} · \$ ${nf(st.money.current!.usd, 2)} · € ${nf(st.money.current!.eur, 2)}',
            style: t.bodySmall?.copyWith(color: cs.outline),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Find a model: brand, model, SKU…',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onSubmitted: (q) {
            widget.onOpenModels(query: q, chip: 'elde');
            search.clear();
          },
        ),
        const SizedBox(height: 12),
        if (n == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text('No models yet. Import your data from More → Import data.',
                textAlign: TextAlign.center, style: t.bodyLarge),
          ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.1,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (var i = 0; i < tiles.length; i++)
              Card(
                color: i == 0 ? cs.primaryContainer : null,
                margin: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onOpenModels(chip: tiles[i][2] as String, sort: tiles[i][3] as String),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(nf(tiles[i][0] as int), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(tiles[i][1] as String, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Breakdown', style: t.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final x in _breakdowns)
                    ButtonSegment(value: x[0] as String, label: Text(x[1] as String)),
                ],
                selected: {hk},
                onSelectionChanged: (s) => setState(() => hk = s.first),
              ),
              const SizedBox(height: 8),
              for (final r in shown) bar(r.key, r.value, r.key != 'Not set'),
              if (rest > 0) bar('${rows.length - top} others', rest, false),
              Text('Tap a bar to see those models.', style: t.bodySmall?.copyWith(color: cs.outline)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Text('Latest additions', style: t.titleMedium),
            ),
            for (final it in recent.take(5)) ItemRow(it, showSheet: true, siblings: recent.take(5).toList()),
          ]),
        ),
      ]),
    );
  }
}

String todayMinus(int days) {
  final d = DateTime.now().subtract(Duration(days: days));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
