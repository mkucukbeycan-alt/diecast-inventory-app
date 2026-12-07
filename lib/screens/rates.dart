// Exchange rates and cost settings: add a day by hand, import a TCMB XML or
// EVDS .xlsx file, delete the last row, change interest and stopaj.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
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

  /// TCMB daily file for [day] (YYYY-MM-DD), or today's latest.
  static Uri tcmbUrl(String? day) {
    if (day == null) {
      return Uri.parse('https://www.tcmb.gov.tr/kurlar/today.xml');
    }
    final y = day.substring(0, 4),
        m = day.substring(5, 7),
        d = day.substring(8);
    return Uri.parse('https://www.tcmb.gov.tr/kurlar/$y$m/$d$m$y.xml');
  }

  /// Weekdays after the latest saved rate up to today (at most 60 days).
  static List<String> missingDays(String? last, String today) {
    final end = DateTime.parse(today);
    var d = last == null
        ? end
        : DateTime.parse(last).add(const Duration(days: 1));
    final earliest = end.subtract(const Duration(days: 60));
    if (d.isBefore(earliest)) d = earliest;
    String iso(DateTime x) =>
        '${x.year}-${'${x.month}'.padLeft(2, '0')}-${'${x.day}'.padLeft(2, '0')}';
    return [
      for (; !d.isAfter(end); d = d.add(const Duration(days: 1)))
        if (d.weekday <= 5) iso(d),
    ];
  }

  /// Fetches TCMB efektif alış rates for the days since the latest saved one.
  /// Only adds new days; never changes rates you already have.
  static Future<void> fetch(BuildContext context, Store st) async {
    final last = st.rates.isEmpty ? null : st.rates.last.date;
    final days = missingDays(last, todayStr());
    final progress = ValueNotifier<String>('Contacting TCMB…');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: progress,
                builder: (_, v, _) => Text(v),
              ),
            ),
          ],
        ),
      ),
    );
    final got = <String, (double, double)>{};
    var failed = 0;
    var offline = false;
    Future<void> one(Uri u) async {
      try {
        final r = await http
            .get(u, headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'})
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 404) return; // holiday, or not published yet
        if (r.statusCode != 200) {
          failed++;
          return;
        }
        for (final (d, us, eu) in parseRateFile('x.xml', r.bodyBytes)) {
          got[d] = (us, eu);
        }
      } catch (e) {
        if ('$e'.contains('host lookup') || '$e'.contains('SocketException')) {
          offline = true;
        }
        failed++;
      }
    }

    for (var i = 0; i < days.length && !offline; i++) {
      progress.value = 'Reading ${fmtD(days[i])} (${i + 1}/${days.length})…';
      await one(tcmbUrl(days[i]));
    }
    if (!offline) {
      progress.value = 'Reading today\'s rates…';
      await one(tcmbUrl(null));
    }
    progress.value = 'Reading deposit interest rates…';
    final dep = await fetchDeposit(st);
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (!context.mounted) return;
    void snack(BuildContext c, String t) =>
        _snack(c, dep.isEmpty ? t : '$t\n$dep');
    final have = {for (final r in st.rates) r.date: r};
    final fresh = got.entries.where((e) => !have.containsKey(e.key)).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (offline && got.isEmpty) {
      return snack(context, 'No internet connection. Try again later.');
    }
    if (fresh.isEmpty) {
      return snack(
        context,
        failed > 0 && got.isEmpty
            ? 'Could not reach TCMB right now. Try again later, or use Import rates.'
            : 'Already up to date${last == null ? '' : ' (latest ${fmtD(last)})'}.',
      );
    }
    for (final e in fresh) {
      have[e.key] = Rate(e.key, e.value.$1, e.value.$2);
    }
    st.saveRates(have.values.toList());
    final l = fresh.last;
    snack(
      context,
      'Added ${fresh.length} day${fresh.length == 1 ? '' : 's'}. Latest ${fmtD(l.key)}: USD ${nf(l.value.$1, 4)}, EUR ${nf(l.value.$2, 4)}.',
    );
  }

  /// Monthly TCMB deposit rates, refreshed weekly by a GitHub job (the
  /// EVDS key stays there). Read through the GitHub API, the same route the
  /// update check uses, with the raw file as a second try.
  static const _depositPath = 'data/deposit_rates.json';
  static final depositUrls = [
    Uri.parse(
      'https://api.github.com/repos/mkucukbeycan-alt/diecast-inventory-app/contents/$_depositPath?ref=main',
    ),
    Uri.parse(
      'https://raw.githubusercontent.com/mkucukbeycan-alt/diecast-inventory-app/main/$_depositPath',
    ),
  ];

  /// Returns a line for the snackbar: what changed, or why it failed.
  static Future<String> fetchDeposit(Store st) async {
    Deposit? parsed;
    var why = '';
    for (final u in depositUrls) {
      try {
        final r = await http
            .get(
              u,
              headers: {
                'Accept': 'application/vnd.github.raw',
                'User-Agent': 'DiecastGarage',
              },
            )
            .timeout(const Duration(seconds: 20));
        if (r.statusCode != 200) {
          why = 'HTTP ${r.statusCode}';
          continue;
        }
        parsed = parseDeposit(utf8.decode(r.bodyBytes));
        if (parsed != null) break;
        why = 'unreadable file';
      } catch (e) {
        why = '$e'.split('\n').first;
        if (why.length > 80) why = why.substring(0, 80);
      }
    }
    if (parsed == null) return 'Deposit rates could not be loaded ($why).';
    bool same(Map<String, double> a, Map<String, double> b) =>
        a.length == b.length && b.entries.every((e) => a[e.key] == e.value);
    final all = [...parsed.months.keys, ...parsed.usdMonths.keys]..sort();
    if (same(st.settings.monthly, parsed.months) &&
        same(st.settings.monthlyUsd, parsed.usdMonths)) {
      return 'Deposit rates up to date (${fmtYm(all.last)}).';
    }
    try {
      await st.saveDeposit(parsed);
    } catch (e) {
      return 'Deposit rates could not be saved (${'$e'.split('\n').first}).';
    }
    return 'Deposit rates loaded to ${fmtYm(all.last)}.';
  }

  static String fmtYm(String ym) =>
      '${ym.substring(5, 7)}.${ym.substring(0, 4)}';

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
            if (st.settings.monthly.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Interest uses TCMB monthly deposit rates '
                  '(TL ${st.depositSeries}, ${st.settings.monthly.length} months'
                  '${st.settings.monthlyUsd.isEmpty ? '' : '; USD ${st.depositUsdSeries}, ${st.settings.monthlyUsd.length} months'}). '
                  'The rate below is only used if they are missing.',
                  style: Theme.of(d).textTheme.bodySmall,
                ),
              ),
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
