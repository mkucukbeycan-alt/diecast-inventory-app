// Categories: add, rename, reorder, merge, and delete empty ones.
// A category is an Excel sheet in the export; its sheet name follows the name.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';

/// Excel sheet name for a category name (no / \ ? * [ ] :, at most 31).
String sheetName(String label) {
  final s = label
      .replaceAll('/', '-')
      .replaceAll(RegExp(r'[\\?*\[\]:]'), '')
      .trim();
  return s.length > 31 ? s.substring(0, 31) : s;
}

class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  static Future<void> open(BuildContext context) {
    final st = StoreScope.of(context);
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoreScope(store: st, child: const CategoriesPage()),
      ),
    );
  }

  static Future<String?> askName(
    BuildContext context,
    String title, [
    String initial = '',
  ]) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(d, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, ctl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  static bool _taken(Store st, String name, [int? except]) => st.cats.any(
    (c) =>
        c.id != except &&
        c.label.trim().toLowerCase() == name.trim().toLowerCase(),
  );

  /// Asks for a name and adds the category; returns it, or null.
  static Future<Cat?> addNew(BuildContext context, Store st) async {
    final n = await askName(context, 'New category');
    if (n == null || n.isEmpty || !context.mounted) return null;
    if (_taken(st, n)) {
      _say(context, 'There is already a "$n".');
      return null;
    }
    final id = st.cats.fold<int>(-1, (m, c) => c.id > m ? c.id : m) + 1;
    final c = Cat(id, n, sheetName(n));
    st.saveCats([...st.cats, c]);
    return c;
  }

  Future<void> _add(BuildContext context, Store st) => addNew(context, st);

  Future<void> _rename(BuildContext context, Store st, Cat c) async {
    final n = await askName(context, 'Rename category', c.label);
    if (n == null || n.isEmpty || n == c.label || !context.mounted) return;
    if (_taken(st, n, c.id)) return _say(context, 'There is already a "$n".');
    st.saveCats([
      for (final x in st.cats) x.id == c.id ? Cat(c.id, n, sheetName(n)) : x,
    ]);
  }

  Future<void> _merge(BuildContext context, Store st, Cat c) async {
    final count = st.inSheet(c.id).length;
    final to = await showDialog<Cat>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('Merge "${c.label}" into…'),
        children: [
          for (final x in st.cats)
            if (x.id != c.id)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, x),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '${x.label}  (${st.inSheet(x.id).length})',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
        ],
      ),
    );
    if (to == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Merge categories?'),
        content: Text(
          'The $count models in "${c.label}" move to the end of "${to.label}" '
          'and are numbered on from its last No. "${c.label}" is then removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Merge'),
          ),
        ],
      ),
    );
    if (ok == true) st.mergeCats(c.id, to.id);
  }

  void _move(Store st, int i, int d) {
    final l = List.of(st.cats);
    final j = i + d;
    if (j < 0 || j >= l.length) return;
    final t = l[i];
    l[i] = l[j];
    l[j] = t;
    st.saveCats(l);
  }

  static void _say(BuildContext context, String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final cats = st.cats;
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, st),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
        children: [
          for (var i = 0; i < cats.length; i++)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                title: Text(cats[i].label),
                subtitle: Text(
                  '${st.inSheet(cats[i].id).length} models · Excel sheet "${cats[i].xl}"',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Move up',
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: i == 0 ? null : () => _move(st, i, -1),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        final c = cats[i];
                        if (v == 'ren') _rename(context, st, c);
                        if (v == 'merge') _merge(context, st, c);
                        if (v == 'down') _move(st, i, 1);
                        if (v == 'del') {
                          st.saveCats([
                            for (final x in st.cats)
                              if (x.id != c.id) x,
                          ]);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'ren',
                          child: Text('Rename'),
                        ),
                        if (cats.length > 1)
                          const PopupMenuItem(
                            value: 'merge',
                            child: Text('Merge into…'),
                          ),
                        if (i < cats.length - 1)
                          const PopupMenuItem(
                            value: 'down',
                            child: Text('Move down'),
                          ),
                        if (st.inSheet(cats[i].id).isEmpty && cats.length > 1)
                          const PopupMenuItem(
                            value: 'del',
                            child: Text('Delete (empty)'),
                          ),
                      ],
                    ),
                  ],
                ),
                onTap: () => _rename(context, st, cats[i]),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Tap a category to rename it. Merging moves its models into another category. Only empty categories can be deleted.',
              style: TextStyle(color: PL.muted),
            ),
          ),
        ],
      ),
    );
  }
}
