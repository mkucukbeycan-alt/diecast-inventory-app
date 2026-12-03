// Since 1.5 a sale lives on the sold model itself (satisTutar, satisPb,
// satisTarih). Older data, and data imported from the web app, has a
// separate negative "Satış Kaydı" row; these are paired up and merged.
import 'models.dart';
import 'scan.dart' show norm;

class SaleMerge {
  final Item sold;
  final Item record;
  const SaleMerge(this.sold, this.record);

  /// Fields to set on the sold model.
  Map<String, dynamic> get fields => {
    'satisTutar': -(record.tutar ?? 0),
    'satisPb': record.pb.isEmpty ? 'TL' : record.pb,
    'satisTarih': record.tarih,
  };
}

/// Pairs each sale record with exactly one sold model in the same category:
/// same SKU when both have one, otherwise same brand, model and details.
/// Ambiguous or unmatched records are left alone.
List<SaleMerge> findSaleMerges(List<Item> items) {
  String key(Item it) => norm(it.sku).isNotEmpty
      ? 'S${it.sheet}:${norm(it.sku)}'
      : 'D${it.sheet}:${norm('${it.marka}|${it.model}|${it.detay}')}';
  final sold = <String, List<Item>>{};
  for (final it in items) {
    if (it.isSold && it.satisTarih.isEmpty) {
      sold.putIfAbsent(key(it), () => []).add(it);
    }
  }
  final recs = <String, List<Item>>{};
  for (final it in items) {
    if (it.durum == 'Satış Kaydı') recs.putIfAbsent(key(it), () => []).add(it);
  }
  final out = <SaleMerge>[];
  recs.forEach((k, rs) {
    final ss = sold[k] ?? const [];
    if (rs.length == 1 && ss.length == 1) {
      out.add(SaleMerge(ss.first, rs.first));
    }
  });
  return out;
}
