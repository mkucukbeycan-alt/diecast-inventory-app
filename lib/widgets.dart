import 'package:material_ui/material_ui.dart';

import 'net_photo.dart';
import 'format.dart';
import 'models.dart';
import 'screens/model_detail.dart';
import 'store.dart';
import 'theme.dart';

class Thumb extends StatelessWidget {
  final Item item;
  final double size;
  const Thumb(this.item, {super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        item.scaleShort,
        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
      ),
    );
    final url = item.thumbUrl.isNotEmpty ? item.thumbUrl : item.imgUrl;
    if (url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: NetPhoto(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

Color statusColor(BuildContext context, String d) {
  switch (d) {
    case 'Koleksiyon':
      return PL.green;
    case 'Sarp Koleksiyon':
      return PL.blue;
    case 'Satılacak':
      return PL.yellow;
    case 'Lükse Dönecek':
      return PL.purple;
    case 'Satış Kaydı':
      return PL.orange;
    case 'Ön Sipariş':
      return const Color(0xFFF48FB1);
    case 'Yolda':
      return const Color(0xFF4DD0E1);
    default:
      return PL.muted;
  }
}

class StatusChip extends StatelessWidget {
  final String durum;

  /// Larger pill with a colour dot, for the model page header.
  final bool large;
  const StatusChip(this.durum, {super.key, this.large = false});
  @override
  Widget build(BuildContext context) {
    final c = statusColor(context, durum);
    if (large) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .10),
          border: Border.all(color: c.withValues(alpha: .6)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              statusLabel(durum),
              style: TextStyle(
                fontSize: 13,
                color: c,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c.withValues(alpha: .6)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(statusLabel(durum), style: TextStyle(fontSize: 11, color: c)),
    );
  }
}

/// One model in a list. No prices, as agreed: costs only on the Costs tab
/// and inside a model's page.
class ItemRow extends StatelessWidget {
  final Item item;
  final bool showSheet;
  final List<Item>? siblings; // for swiping between models on the detail page
  const ItemRow(this.item, {super.key, this.showSheet = false, this.siblings});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final it = item;
    final d = it.title.isNotEmpty ? it.detay : '';
    final r = it.renk;
    final showR = r.isNotEmpty && !d.toLowerCase().contains(r.toLowerCase());
    final meta = [
      it.uretici,
      it.sku.isNotEmpty ? it.sku : (it.sheet == 0 ? 'no SKU' : ''),
      it.scaleShort,
      fmtD(it.tarih),
    ].where((x) => x.isNotEmpty).join(' · ');
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StoreScope(
            store: st,
            child: ModelDetailPage(items: siblings ?? [it], initial: it),
          ),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: PL.forCat(st.catPos(it.sheet)), width: 3),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  it.no.isEmpty ? '·' : it.no,
                  style: t.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
            ),
            Thumb(it),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showSheet)
                    Text(
                      st.catLabel(it.sheet).toUpperCase(),
                      style: t.labelSmall?.copyWith(
                        color: PL.forCat(st.catPos(it.sheet)),
                        letterSpacing: .6,
                      ),
                    ),
                  Text(
                    it.title.isNotEmpty
                        ? it.title
                        : (it.detay.isNotEmpty ? it.detay : '—'),
                    style: t.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (d.isNotEmpty || showR)
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: d),
                          if (d.isNotEmpty && showR)
                            const TextSpan(text: ' · '),
                          if (showR)
                            TextSpan(
                              text: r,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                      style: t.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      style: t.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(it.durum),
          ],
        ),
      ),
    );
  }
}
