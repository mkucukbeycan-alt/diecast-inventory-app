// One-off clean-up of scale values that mean the same thing but were typed
// differently ("1-64", "1/64", "- 1/64 -"). Nothing changes until the user
// confirms the list of changes.

final _scale = RegExp(r'^[\s\-]*(\d+)\s*([-/:])\s*(\d+)[\s\-]*$');

/// For each distinct scale value that should change, its new spelling.
/// All scales get one style: the separator ("-" or "/") that most models
/// already use. Values that are not a plain scale are left alone.
Map<String, String> scaleFixes(Iterable<String> values) {
  var dash = 0, slash = 0;
  for (final v in values) {
    final m = _scale.firstMatch(v.trim());
    if (m == null) continue;
    if (m[2] == '/') {
      slash++;
    } else {
      dash++;
    }
  }
  final sep = slash > dash ? '/' : '-';
  final out = <String, String>{};
  for (final v in values.toSet()) {
    final m = _scale.firstMatch(v.trim());
    if (m == null) continue;
    final to = '${m[1]}$sep${m[3]}';
    if (to != v) out[v] = to;
  }
  return out;
}
