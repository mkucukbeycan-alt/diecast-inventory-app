// Market price check: one-tap store searches, and an estimate made from
// recent sold listings. The phone reads eBay's sold results and Yahoo
// Auctions Japan's closed auctions itself, then Gemini picks the listings
// that are really this model and sums them up. The result is saved on the
// model with its date.
import 'package:http/http.dart' as http;

import 'models.dart';
import 'scan.dart' show geminiText;

/// Words to search for: the SKU when there is one, else the description.
String marketQuery(Item it) {
  if (it.sku.length >= 4) return it.sku.replaceAll(RegExp(r'-[LR]$'), '');
  return [
    it.uretici,
    it.marka,
    it.model,
    it.detay,
    it.scaleShort,
  ].where((x) => x.isNotEmpty).join(' ');
}

/// (label, url) pairs for the search buttons.
List<(String, String)> marketLinks(Item it) {
  final q = Uri.encodeQueryComponent(marketQuery(it));
  return [
    (
      'eBay sold',
      'https://www.ebay.com/sch/i.html?_nkw=$q&LH_Sold=1&LH_Complete=1',
    ),
    (
      'Yahoo JP sold',
      'https://auctions.yahoo.co.jp/closedsearch/closedsearch?p=$q',
    ),
    ('Buyee', 'https://buyee.jp/item/search/query/$q'),
    ('Mercari', 'https://jp.mercari.com/search?keyword=$q&status=sold_out'),
    ('sahibinden', 'https://www.sahibinden.com/arama?query_text=$q'),
  ];
}

const _ua =
    'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

/// Page text around the prices, trimmed to [max] characters.
Future<String> _pageText(String url, RegExp price, {int max = 24000}) async {
  try {
    final r = await http
        .get(
          Uri.parse(url),
          headers: {
            'User-Agent': _ua,
            'Accept-Language': 'en-US,en;q=0.9,ja;q=0.8',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) return '';
    var t = r.body
        .replaceAll(
          RegExp(
            r'<(script|style|noscript|svg)[\s\S]*?</\1>',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'&nbsp;|&#160;'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\s+'), ' ');
    final first = price.firstMatch(t);
    if (first == null) return '';
    t = t.substring((first.start - 1500).clamp(0, t.length));
    return t.length > max ? t.substring(0, max) : t;
  } catch (_) {
    return '';
  }
}

class MarketResult {
  final Map<String, dynamic> data; // saved on the item as 'piyasa'
  const MarketResult(this.data);
}

Future<MarketResult> checkMarket(String key, Item it, String today) async {
  final links = marketLinks(it);
  final ebay = await _pageText(links[0].$2, RegExp(r'\$\s?\d'));
  final yahoo = await _pageText(links[1].$2, RegExp(r'\d[\d,]*\s?円'));
  if (ebay.isEmpty && yahoo.isEmpty) {
    throw const FormatException(
      'Could not read eBay or Yahoo Auctions from this phone right now. Use the search buttons instead.',
    );
  }
  final desc = [
    if (it.uretici.isNotEmpty) 'maker: ${it.uretici}',
    if (it.sku.isNotEmpty) 'SKU: ${it.sku}',
    if (it.marka.isNotEmpty) 'brand: ${it.marka}',
    if (it.model.isNotEmpty) 'model: ${it.model}',
    if (it.detay.isNotEmpty) 'detail: ${it.detay}',
    if (it.renk.isNotEmpty) 'colour: ${it.renk}',
    if (it.olcek.isNotEmpty) 'scale: ${it.olcek}',
  ].join(', ');
  final prompt =
      '''
A diecast collector wants the market value of this model: $desc.
Below is text from search results of sold listings. Use ONLY listings that are this exact model (same maker, item code or livery, colour and scale). Ignore lots, other colours or liveries, other scales, parts and empty boxes. Prices should exclude shipping when you can tell.
Return JSON only:
{"ebay": {"n": number of matching sold listings, "low": lowest USD, "high": highest USD, "typical": typical USD},
 "yahoo": {"n": ..., "low": lowest JPY, "high": highest JPY, "typical": typical JPY},
 "note": "one short sentence, e.g. condition or how sure you are"}
Use null for a source with no matching listings.

EBAY SOLD (USD)
${ebay.isEmpty ? '(not available)' : ebay}

YAHOO AUCTIONS JAPAN CLOSED (JPY)
${yahoo.isEmpty ? '(not available)' : yahoo}''';
  final j = await geminiText(key, prompt);
  num? n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
  Map<String, num>? src(Object? v) {
    if (v is! Map) return null;
    final o = {
      for (final k in ['n', 'low', 'high', 'typical'])
        if (n(v[k]) != null) k: n(v[k])!,
    };
    return (o['n'] ?? 0) > 0 ? o : null;
  }

  return MarketResult({
    'date': today,
    if (src(j['ebay']) != null) 'ebay': src(j['ebay']),
    if (src(j['yahoo']) != null) 'yahoo': src(j['yahoo']),
    'note': '${j['note'] ?? ''}',
    'q': marketQuery(it),
  });
}
