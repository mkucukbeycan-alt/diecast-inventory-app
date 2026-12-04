// "Do I have it?": reads a photo on the phone (ML Kit text + barcodes),
// matches it against the inventory, and can ask Gemini (free tier) for
// loose cars or boxes whose wording differs from the inventory.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;

import 'local_files.dart';
import 'models.dart';

class PhotoRead {
  final String text;
  final List<String> barcodes;
  const PhotoRead(this.text, this.barcodes);
}

Future<PhotoRead> readPhoto(String path) async {
  if (kIsWeb) return const PhotoRead('', []); // no on-device reading
  final input = InputImage.fromFilePath(path);
  final tr = TextRecognizer(script: TextRecognitionScript.latin);
  final bs = BarcodeScanner();
  try {
    final text = await tr.processImage(input);
    final codes = await bs.processImage(input);
    return PhotoRead(text.text, [
      for (final c in codes)
        if ((c.rawValue ?? '').isNotEmpty) c.rawValue!,
    ]);
  } finally {
    await tr.close();
    await bs.close();
  }
}

class Match {
  final Item item;
  final int score;
  final String why;
  const Match(this.item, this.score, this.why);
}

String norm(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

int lev(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

const _stop = {
  'THE',
  'AND',
  'FOR',
  'WITH',
  'SCALE',
  'MODEL',
  'MODELS',
  'DIECAST',
  'CAR',
  'CARS',
  'LIMITED',
  'EDITION',
  'COLLECTION',
  'MADE',
  'CHINA',
  'AGES',
  'WARNING',
};

/// Local matching: barcode, SKU (exact or one character off), then words.
List<Match> localMatches(List<Item> items, PhotoRead read) {
  final whole = norm(read.text);
  final tokens = <String>{
    for (final w in read.text.toUpperCase().split(RegExp(r'[^A-Z0-9\-]+')))
      if (norm(w).length >= 2) norm(w),
  };
  // Pairs of adjacent tokens too, for SKUs printed with a space (MGT 00123).
  final words = read.text.toUpperCase().split(RegExp(r'\s+'));
  for (var i = 0; i + 1 < words.length; i++) {
    final p = norm(words[i] + words[i + 1]);
    if (p.length >= 5) tokens.add(p);
  }
  final codes = read.barcodes.map(norm).toSet();

  final out = <Match>[];
  for (final it in items) {
    var score = 0;
    final why = <String>[];
    final bc = norm(it.s('barcode'));
    if (bc.isNotEmpty && codes.contains(bc)) {
      score += 200;
      why.add('barcode');
    }
    final sku = norm(it.sku);
    if (sku.length >= 4) {
      if (whole.contains(sku)) {
        score += 100;
        why.add('SKU');
      } else if (tokens.any(
        (t) =>
            t.length >= 4 &&
            (t.length - sku.length).abs() <= 1 &&
            lev(t, sku) <= 1,
      )) {
        score += 70;
        why.add('SKU (close)');
      } else {
        final digits = RegExp(r'\d{4,}')
            .allMatches(sku)
            .map((m) => m.group(0)!)
            .toList();
        if (digits.isNotEmpty && whole.contains(digits.last)) {
          score += 25;
          why.add('SKU number');
        }
      }
    }
    var wordHits = 0;
    final seen = <String>{};
    for (final f in [
      it.uretici,
      it.marka,
      it.model,
      it.seri,
      it.detay,
      it.renk,
    ]) {
      for (final w in f.toUpperCase().split(RegExp(r'[^A-Z0-9]+'))) {
        if (w.length < 3 || _stop.contains(w) || !seen.add(w)) continue;
        if (tokens.contains(w) || (w.length >= 5 && whole.contains(w))) {
          wordHits++;
        }
      }
    }
    if (wordHits > 0) {
      score += wordHits * 8;
      why.add('$wordHits word${wordHits > 1 ? 's' : ''}');
    }
    if (score >= 16) out.add(Match(it, score, why.join(' · ')));
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out.take(12).toList();
}

/// Search words to pre-fill the manual search box: the longest readable words.
String guessQuery(PhotoRead read) {
  final w = read.text
      .split(RegExp(r'\s+'))
      .map((x) => x.replaceAll(RegExp(r'[^A-Za-z0-9\-]'), ''))
      .where((x) => x.length >= 4 && !_stop.contains(x.toUpperCase()))
      .toList();
  return w.take(3).join(' ');
}

// ---------------- Gemini (free tier) ----------------

class GeminiError implements Exception {
  final String message;
  const GeminiError(this.message);
  @override
  String toString() => message;
}

String _hideKey(String s, String key) =>
    key.isEmpty ? s : s.replaceAll(key, '…');

class GeminiResult {
  final String seen;
  final List<(String id, String why)> matches;
  const GeminiResult(this.seen, this.matches);
}

List<String>? _models;

/// Flash models this key can use, fastest first: lite ones, then the bigger
/// flash models as a fallback. Busy or
/// retired models are skipped, so the app keeps working as names change.
Future<List<String>> _candidates(String key) async {
  if (_models != null) return _models!;
  final out = <String>[];
  try {
    final r = await http
        .get(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models?pageSize=200',
          ),
          headers: {'x-goog-api-key': key},
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final list = (jsonDecode(r.body)['models'] as List)
          .cast<Map<String, dynamic>>();
      final names =
          [
                for (final m in list)
                  if ((m['supportedGenerationMethods'] as List? ?? const [])
                      .contains('generateContent'))
                    '${m['name']}'.replaceFirst('models/', ''),
              ]
              .where(
                (n) =>
                    n.contains('flash') &&
                    !RegExp(r'image|tts|live|audio|omni|8b').hasMatch(n),
              )
              .toList();
      double ver(String n) =>
          double.tryParse(
            RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(n)?.group(1) ?? '0',
          ) ??
          0;
      bool lite(String n) => n.contains('lite');
      bool pre(String n) => RegExp(r'preview|exp').hasMatch(n);
      // Lite models first: they answer in seconds, while the bigger flash
      // models are often overloaded on the free tier or take minutes.
      if (names.contains('gemini-flash-lite-latest')) {
        out.add('gemini-flash-lite-latest');
      }
      final lites =
          names.where((n) => ver(n) > 0 && lite(n) && !pre(n)).toList()
            ..sort((a, b) => ver(b).compareTo(ver(a)));
      out.addAll(lites.take(1));
      if (names.contains('gemini-flash-latest')) out.add('gemini-flash-latest');
      final numbered =
          names.where((n) => ver(n) > 0 && !lite(n) && !pre(n)).toList()
            ..sort((a, b) => ver(b).compareTo(ver(a)));
      out.addAll(numbered.take(2));
    }
  } catch (_) {}
  if (out.isEmpty) {
    return const [
      'gemini-flash-lite-latest',
      'gemini-flash-latest',
    ]; // don't cache a failed lookup
  }
  return _models = out;
}

Future<GeminiResult> askGemini(
  String key,
  String imagePath,
  List<Item> items,
  Map<int, String> catLabels,
) async {
  final bytes = await readLocal(imagePath);
  final catalog = StringBuffer();
  for (final it in items) {
    catalog.writeln(
      [
        it.id,
        catLabels[it.sheet] ?? '',
        it.uretici,
        it.sku,
        it.marka,
        it.model,
        it.detay,
        it.renk,
        it.scaleShort,
        statusLabel(it.durum),
      ].join(' | '),
    );
  }
  final prompt = '''
You help a diecast model car collector check whether he already owns the model in the photo.
The photo shows a model car, its box, or both. Read the maker, SKU / item code, car, livery, colour and scale you can see.
Then compare with his inventory below (one model per line: id | category | maker | SKU | brand | model | detail | colour | scale | status).
His wording often differs from the box (e.g. "HEC 2024 Carbon Fiber" vs "Nissan R35 Carbon Black"), so match on meaning, livery and colour, not exact words.
Return JSON only: {"seen": "one short line describing what the photo shows", "matches": [{"id": "<id from the list>", "why": "short reason"}]}
List at most 5 matches, best first. Same car in a different colour or livery is NOT a match unless nothing closer exists; say so in "why". Return an empty list if none fit.

INVENTORY
$catalog''';
  final text = await _generate(key, [
    {
      'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(bytes)},
    },
    {'text': prompt},
  ]);
  final j = _json(text);
  final ids = items.map((e) => e.id).toSet();
  return GeminiResult('${j['seen'] ?? ''}', [
    for (final m in (j['matches'] as List? ?? const []))
      if (m is Map && ids.contains('${m['id']}'))
        ('${m['id']}', '${m['why'] ?? ''}'),
  ]);
}

/// Sends [parts] to the first Gemini model that answers; returns its text.
Future<String> _generate(String key, List<Map<String, dynamic>> parts) async {
  final body = jsonEncode({
    'contents': [
      {'parts': parts},
    ],
    'generationConfig': {
      'responseMimeType': 'application/json',
      'temperature': 0.1,
    },
  });
  http.Response? r;
  String lastErr = 'no model available';
  var offline = false;
  for (final model in await _candidates(key)) {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        r = await http
            .post(
              Uri.parse(
                'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
              ),
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': key,
              },
              body: body,
            )
            .timeout(const Duration(seconds: 45));
      } catch (e) {
        r = null;
        if (e is SocketException ||
            '$e'.contains('host lookup') ||
            '$e'.contains('SocketException')) {
          offline = true;
          await Future.delayed(const Duration(seconds: 2));
          continue;
        }
        lastErr = e is TimeoutException ? 'no answer in 45 seconds' : '$e';
        if (e is TimeoutException) break; // too slow: next model
        continue;
      }
      offline = false;
      if (r.statusCode == 200) break;
      try {
        lastErr = '${jsonDecode(r.body)['error']['message']}';
      } catch (_) {
        lastErr = 'HTTP ${r.statusCode}';
      }
      // Busy (503) or over quota (429): wait a moment, then try again or move on.
      if (r.statusCode == 503 || r.statusCode == 429) {
        await Future.delayed(const Duration(seconds: 2));
        continue;
      }
      break; // retired or not allowed: next model
    }
    if (r != null && r.statusCode == 200) break;
    if (offline) break; // no network: other models won't help
  }
  if (r == null || r.statusCode != 200) {
    if (offline) {
      throw const GeminiError(
        'Could not reach Google from this phone. Check Wi-Fi or mobile data, '
        'or turn off a DNS / ad blocker (Private DNS) if you use one, then tap Ask Gemini again.',
      );
    }
    throw GeminiError(
      'Gemini is busy or unavailable right now (${_hideKey(lastErr, key)}). Try again in a minute.',
    );
  }
  final text =
      (((jsonDecode(r.body)['candidates'] as List).first['content']['parts']
                  as List)
              .map((p) => p['text'] ?? '')
              .join())
          .trim();
  return text;
}

Map<String, dynamic> _json(String text) {
  final cleaned = text.replaceAll(RegExp(r'^```(json)?|```$'), '').trim();
  return jsonDecode(cleaned) as Map<String, dynamic>;
}

/// "Add from photo": reads the box or car and returns form values in the
/// inventory's own style (field names as stored). [examples] gives the
/// values already used for maker, scale, material and series.
Future<Map<String, String>> geminiReadFields(
  String key,
  String imagePath,
  Map<String, List<String>> examples,
  List<String> categories,
) async {
  final bytes = await readLocal(imagePath);
  final ex = StringBuffer();
  examples.forEach((k, v) => ex.writeln('$k: ${v.take(40).join(' | ')}'));
  final prompt =
      '''
Read this photo of a diecast model car (box, car, or both) for a collector's inventory.
Return JSON only with these keys (empty string when not visible or unsure):
{"uretici": maker of the model (e.g. Mini GT, Pop Race, Tarmac Works),
 "sku": item code exactly as printed (e.g. MGT00512),
 "marka": car brand or team,
 "model": car model,
 "detay": short description: livery, race and number, edition,
 "renk": main colour in English,
 "olcek": scale,
 "malzeme": material,
 "seri": series or type,
 "kategori": one of: ${categories.join(' | ')}}
Write values the same way as these existing values when they fit:
$ex''';
  final text = await _generate(key, [
    {
      'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(bytes)},
    },
    {'text': prompt},
  ]);
  final j = _json(text);
  return {
    for (final e in j.entries)
      if ('${e.value ?? ''}'.trim().isNotEmpty) e.key: '${e.value}'.trim(),
  };
}

/// Text-only question that expects a JSON answer.
Future<Map<String, dynamic>> geminiText(String key, String prompt) async =>
    _json(
      await _generate(key, [
        {'text': prompt},
      ]),
    );

/// Likely SKUs in text read from the underside of a box, best first.
/// [known] are the SKUs already in the inventory: their letter prefixes
/// (MGT, PRB…) and lengths push look-alikes up the list.
List<String> skuCandidates(String text, Iterable<String> known) {
  final prefixes = <String>{};
  final lengths = <int>{};
  for (final k in known) {
    final n = norm(k);
    if (n.length < 4) continue;
    lengths.add(n.length);
    final p = RegExp(r'^[A-Z]+').firstMatch(n)?.group(0);
    if (p != null && p.length >= 2) prefixes.add(p);
  }
  final scores = <String, int>{};
  void add(String raw, int bonus) {
    final t = raw
        .toUpperCase()
        .replaceAll(RegExp(r'^[^A-Z0-9]+|[^A-Z0-9]+$'), '')
        .replaceAll(RegExp(r'[^A-Z0-9\-/.]'), '');
    final n = norm(t);
    if (n.length < 4 || n.length > 20) return;
    if (!RegExp(r'\d').hasMatch(n)) return;
    final letters = RegExp(r'[A-Z]').hasMatch(n);
    if (!letters && (n.length < 5 || n.length >= 12)) return; // EAN digits
    var s = bonus + (letters ? 20 : 0);
    final p = RegExp(r'^[A-Z]+').firstMatch(n)?.group(0);
    if (p != null && prefixes.contains(p)) s += 50;
    if (lengths.contains(n.length)) s += 10;
    if (RegExp(r'^\d{4}$').hasMatch(n)) s -= 30; // probably a year
    final prev = scores[t];
    if (prev == null || prev < s) scores[t] = s;
  }

  for (final line in text.split('\n')) {
    final words = line.trim().split(RegExp(r'\s+'));
    for (var i = 0; i < words.length; i++) {
      add(words[i], 0);
      // "MGT 00123" printed with a space.
      if (i + 1 < words.length &&
          RegExp(r'^[A-Za-z]{2,5}-?$').hasMatch(words[i]) &&
          RegExp(r'^\d').hasMatch(words[i + 1])) {
        add('${words[i]}${words[i + 1]}', 5);
      }
    }
  }
  final out = scores.keys.toList()
    ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
  return out.take(8).toList();
}
