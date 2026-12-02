// Wish list (İstek Listesi): add, edit, delete, and "Bought it" which opens
// the new-model form prefilled and removes the entry once saved.
import 'package:material_ui/material_ui.dart';

import '../edit.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import 'editor.dart';

class WishPage extends StatelessWidget {
  const WishPage({super.key});

  static Future<void> open(BuildContext context) {
    final st = StoreScope.of(context);
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreScope(store: st, child: const WishPage()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final list = [...st.wish]..sort((a, b) => a.ord.compareTo(b.ord));
    return Scaffold(
      appBar: AppBar(title: const Text('WISH LIST')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: PL.red,
        foregroundColor: Colors.white,
        onPressed: () => _edit(context, st, null),
        child: const Icon(Icons.add),
      ),
      body: list.isEmpty
          ? const Center(child: Text('Nothing on the wish list.'))
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final w = list[i];
                final price = w.raw['fiyat'] is num
                    ? w.raw['fiyat'] as num
                    : null;
                return ListTile(
                  title: Text(w.detay.isEmpty ? w.title : w.detay),
                  subtitle: Text(
                    [
                      st.catLabel(w.sheet),
                      if (w.seri.isNotEmpty) w.seri,
                      if (w.renk.isNotEmpty) w.renk,
                      if (w.s('not').isNotEmpty) w.s('not'),
                    ].join(' · '),
                  ),
                  trailing: price == null ? null : Text(tl(price)),
                  onTap: () => _edit(context, st, w),
                );
              },
            ),
    );
  }

  Future<void> _edit(BuildContext context, Store st, Item? w) async {
    final r = w?.raw ?? const {};
    final c = {
      for (final k in ['detay', 'seri', 'model', 'renk', 'not'])
        k: TextEditingController(text: '${r[k] ?? ''}'),
      'fiyat': TextEditingController(
        text: r['fiyat'] == null ? '' : '${r['fiyat']}',
      ),
    };
    var sheet = w?.sheet ?? (st.cats.isNotEmpty ? st.cats.first.id : 0);
    Map<String, dynamic> read() {
      final f = parseAmt(c['fiyat']!.text);
      return {
        'sheet': sheet,
        for (final k in ['detay', 'seri', 'model', 'renk', 'not'])
          k: c[k]!.text.trim(),
        'fiyat': f.err ? null : f.v,
        'ord':
            r['ord'] ??
            st.wish.fold<num>(0, (m, x) => x.ord > m ? x.ord : m) + 1,
      };
    }

    final act = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(w == null ? 'Add to wish list' : 'Wish list item'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: c['detay'],
                decoration: const InputDecoration(labelText: 'Details'),
              ),
              DropdownButtonFormField<int>(
                initialValue: st.cats.any((k) => k.id == sheet) ? sheet : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final k in st.cats)
                    DropdownMenuItem(value: k.id, child: Text(k.label)),
                ],
                onChanged: (v) => set(() => sheet = v ?? sheet),
              ),
              TextField(
                controller: c['fiyat'],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Price (TL)'),
              ),
              TextField(
                controller: c['seri'],
                decoration: const InputDecoration(labelText: 'Series / type'),
              ),
              TextField(
                controller: c['model'],
                decoration: const InputDecoration(labelText: 'Model'),
              ),
              TextField(
                controller: c['renk'],
                decoration: const InputDecoration(labelText: 'Colour'),
              ),
              TextField(
                controller: c['not'],
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
          actions: [
            if (w != null)
              TextButton(
                onPressed: () => Navigator.pop(d, 'del'),
                child: const Text('Delete'),
              ),
            if (w != null)
              TextButton(
                onPressed: () => Navigator.pop(d, 'buy'),
                child: const Text('Bought it'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(d, 'save'),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (act == null || !context.mounted) return;
    final d = read();
    if (act == 'save') {
      if ('${d['detay']}'.isEmpty) return;
      st.saveWish(d, id: w?.id);
    } else if (act == 'del') {
      st.deleteWish(w!.id);
    } else if (act == 'buy') {
      await EditorPage.addNew(
        context,
        sheet: sheet,
        wishId: w!.id,
        values: {
          'detay': d['detay'],
          'seri': d['seri'],
          'model': d['model'],
          'renk': d['renk'],
          if (d['fiyat'] != null) 'tutar': d['fiyat'],
          if (sheet == 0) 'olcek': '- 1/64 -',
        },
      );
    }
  }
}
