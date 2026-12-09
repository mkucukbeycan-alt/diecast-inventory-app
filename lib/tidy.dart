// One-off clean-up of scale values that mean the same thing but were typed
// differently ("1-64", "1/64", "- 1/64 -"). Nothing changes until the user
// confirms the list of changes.

final _scale = RegExp(r'^[\s\-]*(\d+)\s*([-/:])\s*(\d+)[\s\-]*$');

/// For each distinct scale value that should change, its new spelling.
/// Every scale is written as "- 1/64 -", Mehmet's choice: the dashes stop
/// Excel from reading 1/64 as a date or a formula. Values that are not a
/// plain scale are left alone.
Map<String, String> scaleFixes(Iterable<String> values) {
  final out = <String, String>{};
  for (final v in values.toSet()) {
    final m = _scale.firstMatch(v.trim());
    if (m == null) continue;
    final to = '- ${m[1]}/${m[3]} -';
    if (to != v) out[v] = to;
  }
  return out;
}
