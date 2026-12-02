// Exchange rates and cost settings: add a day by hand, import a TCMB XML or
// EVDS .xlsx file, delete the last row, change interest and stopaj.
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart';
import '../format.dart';
import '../money.dart';
import '../store.dart';

class RateActions {
  static Future<void> add(BuildContext context, Store st) async {
    var date = todayStr();
    final u = TextEditingController(), e = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Add a rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('TCMB efektif alış for that day.'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(fmtD(date)),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: d,
                    initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                  );
                  if (p != null) set(() => date = todayStr(p));
                },
              ),
              TextField(
                controller: u,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'USD'),
              ),
              TextField(
                controller: e,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'EUR'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final uv = parseNum(u.text), ev = parseNum(e.text);
    if (!(uv > 0) || !(ev > 0)) {
      if (context.mounted) _snack(context, 'Enter both rates.');
      return;
    }
    st.saveRates([
      ...st.rates.where((r) => r.date != date),
      Rate(date, uv, ev),
    ]);
    if (context.mounted) _snack(context, 'Rate saved');
  }

  static Future<void> import(BuildContext context, Store st) async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xml', 'xlsx'],
    );
    if (f == null) return;
    List<(String, double, double)> got;
    try {
      got = parseRateFile(f.name, await f.xFile.readAsBytes());
    } catch (e) {
      if (context.mounted) {
        _snack(
          context,
          e is FormatException ? e.message : 'Could not read this file.',
        );
      }
      return;
    }
    got.sort((a, b) => a.$1.compareTo(b.$1));
    final have = {for (final r in st.rates) r.date: r};
    var add = 0, chg = 0;
    for (final (d, u, e) in got) {
      final o = have[d];
      if (o == null) {
        add++;
      } else if ((o.usd - u).abs() > 1e-9 || (o.eur - e).abs() > 1e-9) {
        chg++;
      }
    }
    if (!context.mounted) return;
    final range = '${fmtD(got.first.$1)} – ${fmtD(got.last.$1)}';
    if (add == 0 && chg == 0) {
      _snack(
        context,
        '${got.length} days found ($range). All already up to date.',
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${got.length} days found'),
        content: Text(
          '$range\n$add new, $chg with different values.\n\n'
          'Latest: ${fmtD(got.last.$1)} · USD ${nf(got.last.$2, 4)} · EUR ${nf(got.last.$3, 4)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final (d, u, e) in got) {
      have[d] = Rate(d, u, e);
    }
    st.saveRates(have.values.toList());
    if (context.mounted) _snack(context, 'Imported: $add new, $chg updated.');
  }

  static Future<void> deleteLast(BuildContext context, Store st) async {
    if (st.rates.isEmpty) return;
    final last = st.rates.last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete the latest rate?'),
        content: Text(
          '${fmtD(last.date)} · USD ${nf(last.usd, 4)} · EUR ${nf(last.eur, 4)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) st.saveRates(st.rates.sublist(0, st.rates.length - 1));
  }

  static Future<void> settings(BuildContext context, Store st) async {
    String pct(double v) =>
        (v * 100).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    final f = TextEditingController(text: pct(st.settings.faiz)),
        s = TextEditingController(text: pct(st.settings.stopaj));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Cost settings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: f,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Deposit interest per year',
                suffixText: '%',
              ),
            ),
            TextField(
              controller: s,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Stopaj (withholding tax)',
                suffixText: '%',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final fv = parseNum(f.text), sv = parseNum(s.text);
    if (!(fv >= 0) || !(sv >= 0)) {
      if (context.mounted) _snack(context, 'Invalid value');
      return;
    }
    st.saveSettings(fv / 100, sv / 100);
    if (context.mounted) _snack(context, 'Settings saved');
  }

  static void _snack(BuildContext context, String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
}
