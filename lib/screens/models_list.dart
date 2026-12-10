// Models: category tabs (+ All), search, quick chips, column filters with
// counts, sort menu. List rows show no prices.
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../filters.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_photo.dart';
import 'categories.dart';
import 'editor.dart';

class ModelsListPage extends StatefulWidget {
  const ModelsListPage({super.key});
  @override
  State<ModelsListPage> createState() => ModelsListPageState();
}

class ModelsListPageState extends State<ModelsListPage> {
  int? sheet; // null = All
  String chip = 'elde';
  String sort = 'ord';
  final filters = <String, String>{};
  final q = TextEditingController();

  final searchFocus = FocusNode();

  void preset({
    String? query,
    Map<String, String>? filters,
    String? chip,
    String? sort,
    bool focusSearch = false,
  }) {
    if (focusSearch) searchFocus.requestFocus();
    setState(() {
      sheet = null;
      q.text = query ?? '';
      this.filters
        ..clear()
        ..addAll(filters ?? {});
      if (chip != null) this.chip = chip;
      if (sort != null) this.sort = sort;
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    if (sheet != null && !st.cats.any((c) => c.id == sheet)) sheet = null;
    final base = sheet == null ? st.items : st.inSheet(sheet!);
    final list = applyAll(
      st,
      base,
      query: q.text,
      chip: chip,
      filters: filters,
      sort: sort,
    );
    int countIn(int? id) => (id == null ? st.items : st.inSheet(id))
        .where((x) => x.isInHand)
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add model',
        backgroundColor: PL.red,
        foregroundColor: Colors.white,
        onPressed: () => _add(context),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('THE COLLECTION', style: PL.heading(26)),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                children: [
                  _tab(
                    'All',
                    countIn(null),
                    sheet == null,
                    PL.red,
                    () => setState(() => sheet = null),
                  ),
                  for (var i = 0; i < st.cats.length; i++)
                    _tab(
                      st.cats[i].label,
                      countIn(st.cats[i].id),
                      sheet == st.cats[i].id,
                      PL.forCat(i),
                      () => setState(() => sheet = st.cats[i].id),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: q,
                      focusNode: searchFocus,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search',
                        isDense: true,
                        border: const OutlineInputBorder(),
                        suffixIcon: q.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(() => q.clear()),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Filters',
                    icon: Badge(
                      isLabelVisible: filters.isNotEmpty,
                      label: Text('${filters.length}'),
                      child: const Icon(Icons.filter_list),
                    ),
                    onPressed: () => _openFilters(st, base),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Sort',
                    icon: const Icon(Icons.sort),
                    initialValue: sort,
                    onSelected: (v) => setState(() => sort = v),
                    itemBuilder: (_) => [
                      for (final o in sortOptions)
                        CheckedPopupMenuItem(
                          value: o[0],
                          checked: sort == o[0],
                          child: Text(o[1]),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final c in quickChips)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(c[1]),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        labelStyle: TextStyle(
                          color: chip == c[0] ? Colors.white : PL.text,
                          fontSize: 13,
                        ),
                        selected: chip == c[0],
                        onSelected: (_) => setState(() => chip = c[0]),
                      ),
                    ),
                ],
              ),
            ),
            if (filters.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final e in filters.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: InputChip(
                          label: Text('${_fLabel(e.key)}: ${e.value}'),
                          onDeleted: () =>
                              setState(() => filters.remove(e.key)),
                        ),
                      ),
                    TextButton(
                      onPressed: () => setState(filters.clear),
                      child: const Text('Clear filters'),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${list.length}',
                      style: TextStyle(color: cs.outline, fontSize: 12),
                    ),
                  ),
                  if (list.isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _toGallery(st, list),
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 18,
                      ),
                      label: const Text('To Gallery'),
                    ),
                  if (list.isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _moveShown(st, list),
                      icon: const Icon(Icons.drive_file_move_outline, size: 18),
                      label: const Text('Move these'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('No models match this search.'))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => ItemRow(
                        list[i],
                        showSheet: sheet == null,
                        siblings: list,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Adds the photos of the models now shown to the Gallery (same files).
  Future<void> _toGallery(Store st, List<Item> shown) async {
    final g = st.gallery;
    final withPic = shown.where((x) => x.hasPicture).toList();
    final already = withPic.where((x) => g.modelPhotoEntry(x) != null).length;
    final n = withPic.length - already;
    final noPic = shown.length - withPic.length;
    final notes = [
      if (already > 0) '$already already in the Gallery',
      if (noPic > 0) '$noPic without a photo',
    ];
    if (n == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nothing to add: ${notes.isEmpty ? 'no photos' : notes.join(', ')}.',
          ),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Add $n model photo${n == 1 ? '' : 's'} to the Gallery?'),
        content: Text(
          [
            'They use the same files as the model pages, so nothing is copied. '
                'Removing them from the Gallery never deletes them from their '
                'model pages.',
            if (notes.isNotEmpty) 'Skipped: ${notes.join(', ')}.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final added = g.addModelPhotos(withPic);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$added model photos added to the Gallery.')),
    );
  }

  /// Moves the models now shown to another (or a new) category.
  Future<void> _moveShown(Store st, List<Item> shown) async {
    final list = List.of(shown);
    final to = await showDialog<Object>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('Move these ${list.length} to…'),
        children: [
          for (final c in st.cats)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(c.label, style: const TextStyle(fontSize: 16)),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'new'),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '+ New category…',
                style: TextStyle(fontSize: 16, color: PL.red),
              ),
            ),
          ),
        ],
      ),
    );
    if (to == null || !mounted) return;
    Cat? cat = to is Cat ? to : null;
    final isNew = to == 'new';
    if (isNew) {
      cat = await CategoriesPage.addNew(context, st);
      if (cat == null || !mounted) return;
    }
    final n = list.where((x) => x.sheet != cat!.id).length;
    if (n == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('They are all in ${cat!.label} already.')),
      );
      return;
    }
    if (!isNew) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Move $n models to ${cat!.label}?'),
          content: const Text(
            'They go to the end of that category and are numbered on from its last No.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Move'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    st.moveItems(list, cat!.id);
    setState(() => sheet = cat!.id);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Moved $n models to ${cat.label}.')));
  }

  Future<void> _add(BuildContext context) async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('ADD A MODEL', style: PL.heading(24)),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note, color: PL.red),
              title: const Text('Type it in'),
              onTap: () => Navigator.pop(c, 'form'),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: PL.yellow,
              ),
              title: const Text('From a photo'),
              subtitle: const Text(
                'Box or car; Gemini fills in what it can read',
              ),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: PL.yellow,
              ),
              title: const Text('From the gallery'),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (how == null || !context.mounted) return;
    if (how == 'form') {
      await EditorPage.addNew(context, sheet: sheet);
    } else {
      await AddFromPhoto.start(
        context,
        source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
    }
  }

  Widget _tab(String label, int n, bool sel, Color color, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: ChoiceChip(
          showCheckmark: false,
          avatar: sel ? null : CircleAvatar(backgroundColor: color, radius: 5),
          label: Text('$label  $n'),
          labelStyle: TextStyle(
            color: sel
                ? (color == PL.yellow || color == PL.green
                      ? PL.bg
                      : Colors.white)
                : PL.text,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
          ),
          selectedColor: color,
          selected: sel,
          onSelected: (_) => onTap(),
        ),
      );

  String _fLabel(String k) =>
      filterKeys.firstWhere((f) => f[0] == k, orElse: () => [k, k])[1];

  Future<void> _openFilters(Store st, List<Item> base) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          // Counts for each column reflect the other active filters.
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: .8,
            builder: (_, scroll) => ListView(
              controller: scroll,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Text(
                        'Filters',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          setState(filters.clear);
                          setSheet(() {});
                        },
                        child: const Text('Clear filters'),
                      ),
                    ],
                  ),
                ),
                for (final f in filterKeys)
                  if (!(f[0] == 'sheet' && sheet != null))
                    ListTile(
                      title: Text(f[1]),
                      subtitle: Text(filters[f[0]] ?? 'Any'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final v = await _pickValue(st, base, f[0], f[1]);
                        if (v == null) return;
                        setState(
                          () => v.isEmpty
                              ? filters.remove(f[0])
                              : filters[f[0]] = v,
                        );
                        setSheet(() {});
                      },
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Picker with type-to-search and counts. Returns '' for "Any".
  Future<String?> _pickValue(
    Store st,
    List<Item> base,
    String key,
    String label,
  ) {
    final others = Map.of(filters)..remove(key);
    final l = applyAll(st, base, query: q.text, chip: chip, filters: others);
    final counts = <String, int>{};
    for (final it in l) {
      final v = filterValue(st, it, key);
      if (v.isEmpty) continue;
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final values = counts.keys.toList()
      ..sort((a, b) => compareFilterValues(st, key, a, b));
    final search = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final s = search.text.trim().toLowerCase();
          final shown = s.isEmpty
              ? values
              : values
                    .where(
                      (v) =>
                          v
                              .toLowerCase()
                              .split(RegExp(r'[\s/·\-]+'))
                              .any((w) => w.startsWith(s)) ||
                          v.toLowerCase().startsWith(s),
                    )
                    .toList();
          return AlertDialog(
            title: Text(label),
            contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            content: SizedBox(
              width: double.maxFinite,
              height: 420,
              child: Column(
                children: [
                  if (values.length > 8)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: TextField(
                        controller: search,
                        autofocus: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Type to search',
                          isDense: true,
                        ),
                        onChanged: (_) => setD(() {}),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      children: [
                        ListTile(
                          title: const Text('Any'),
                          onTap: () => Navigator.pop(ctx, ''),
                        ),
                        for (final v in shown)
                          ListTile(
                            title: Text(v),
                            trailing: Text('${counts[v]}'),
                            selected: filters[key] == v,
                            onTap: () => Navigator.pop(ctx, v),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }
}
