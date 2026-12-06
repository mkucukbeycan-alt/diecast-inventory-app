// Costs: totals per category and overall, same maths as the Excel.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../money.dart';
import '../store.dart';
import '../theme.dart';

class CostsPage extends StatelessWidget {
  const CostsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final m = st.money;
    if (m.current == null) {
      return const SafeArea(
        child: Center(
          child: Text('No exchange rates yet. Import your data first.'),
        ),
      );
    }
    final total = m.sums(st.items);
    final per = [for (final c in st.cats) (c, m.sums(st.inSheet(c.id)))];
    final priced =
        st.items.where((x) => x.tutar != null && (x.tutar ?? 0) > 0).toList()
          ..sort((a, b) => (m.calc(b).usd ?? 0).compareTo(m.calc(a).usd ?? 0));

    Widget block(String title, Totals s, {bool main = false, Color? accent}) =>
        Card(
          color: main ? PL.redDark : null,
          shape: main
              ? null
              : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: (accent ?? PL.border).withValues(alpha: .7),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (accent != null) ...[
                      CircleAvatar(radius: 5, backgroundColor: accent),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: Text(title, style: t.titleMedium)),
                    Text('${s.n} in hand', style: t.bodySmall),
                  ],
                ),
                const SizedBox(height: 6),
                _kv(context, 'Cost USD', usd(s.usd), big: true),
                _kv(context, 'Spent TL', tl(s.harc)),
                _kv(context, 'Deposit TL', tl(s.mev)),
                if (st.settings.monthlyUsd.isNotEmpty)
                  _kv(context, 'Deposit USD', usd(s.mevUsd)),
                _kv(context, 'Today USD based', tl(s.bUsd)),
                _kv(
                  context,
                  'Today TL based',
                  '${tl(s.bTl)}  (${usd(s.bTlUsd)})',
                ),
              ],
            ),
          ),
        );

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('COSTS', style: PL.heading(26)),
          Text(
            'FX ${fmtD(m.current!.date)} · \$ ${nf(m.current!.usd, 2)} · € ${nf(m.current!.eur, 2)} · '
            '${st.settings.interestLabel}, stopaj ${(st.settings.stopaj * 100).toStringAsFixed(0)}%',
            style: t.bodySmall?.copyWith(color: cs.outline),
          ),
          const SizedBox(height: 8),
          block('All categories', total, main: true),
          for (var i = 0; i < per.length; i++)
            block(per[i].$1.label, per[i].$2, accent: PL.forCat(i)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Most expensive', style: t.titleMedium),
                  for (final it in priced.where((x) => x.isInHand).take(10))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${it.title} ${it.detay}'.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(usd(m.calc(it).usd), style: t.titleSmall),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (total.soldFor > 0 || st.items.any((x) => x.isSold))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sales', style: t.titleMedium),
                    const SizedBox(height: 6),
                    _kv(
                      context,
                      'Models sold',
                      '${st.items.where((x) => x.isSold).length}',
                    ),
                    _kv(context, 'They cost', usd(total.soldCost)),
                    _kv(context, 'Sold for', usd(total.soldFor)),
                    _kv(
                      context,
                      'Profit',
                      usd(total.soldFor - total.soldCost),
                      big: true,
                    ),
                    if (st.items.any((x) => x.isSold && x.satisTutar == null))
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${st.items.where((x) => x.isSold && x.satisTutar == null).length} sold model(s) without a sale price are not counted here.',
                          style: t.bodySmall?.copyWith(color: cs.outline),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'Sold models stay in the totals minus their sale price; their deposit interest stops on the sale date.',
              style: t.bodySmall?.copyWith(color: cs.outline),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v, {bool big = false}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(k, style: t.bodyMedium)),
          Text(v, style: big ? PL.display(26, color: PL.yellow) : t.bodyMedium),
        ],
      ),
    );
  }
}
