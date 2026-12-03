// In-app updates: looks for a newer APK among the GitHub releases, downloads
// it and opens Android's installer. Works with a public repository, or with a
// read-only token saved under More when the repository is private.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _repo = 'mkucukbeycan-alt/diecast-inventory-app';

class AppUpdate {
  final String version; // e.g. 1.4.0.21
  final int build;
  final String apiUrl; // asset API url (works with a token)
  final String webUrl; // browser download url (works when public)
  final String notes;
  const AppUpdate(
    this.version,
    this.build,
    this.apiUrl,
    this.webUrl,
    this.notes,
  );
}

Map<String, String> _headers(String token) => {
  'Accept': 'application/vnd.github+json',
  if (token.isNotEmpty) 'Authorization': 'Bearer $token',
};

/// The newest release if it is newer than this app, else null.
/// Throws a readable message when GitHub can't be reached or refuses.
Future<AppUpdate?> checkForUpdate(String token) async {
  final info = await PackageInfo.fromPlatform();
  final mine = int.tryParse(info.buildNumber) ?? 0;
  final r = await http
      .get(
        Uri.parse('https://api.github.com/repos/$_repo/releases?per_page=15'),
        headers: _headers(token),
      )
      .timeout(const Duration(seconds: 20));
  if (r.statusCode == 404 || r.statusCode == 401) {
    throw const UpdateError(
      'GitHub did not show the releases. The repository is private: make it public, '
      'or paste a read-only GitHub token under More → Update token.',
    );
  }
  if (r.statusCode != 200) {
    throw UpdateError('GitHub answered ${r.statusCode}. Try again later.');
  }
  AppUpdate? best;
  for (final rel in (jsonDecode(r.body) as List).cast<Map<String, dynamic>>()) {
    final m = RegExp(r'^v(\d+\.\d+\.\d+)\.(\d+)$')
        .firstMatch('${rel['tag_name']}');
    if (m == null || rel['draft'] == true) continue;
    final assets = (rel['assets'] as List).cast<Map<String, dynamic>>();
    final apk = assets
        .where((a) => '${a['name']}'.endsWith('.apk'))
        .firstOrNull;
    if (apk == null) continue;
    final build = int.parse(m[2]!);
    if (best == null || build > best.build) {
      best = AppUpdate(
        '${m[1]}.${m[2]}',
        build,
        '${apk['url']}',
        '${apk['browser_download_url']}',
        '${rel['body'] ?? ''}',
      );
    }
  }
  return best != null && best.build > mine ? best : null;
}

/// Downloads the APK and opens the installer. [onProgress] gets 0..1.
Future<void> installUpdate(
  AppUpdate u,
  String token,
  void Function(double) onProgress,
) async {
  final client = http.Client();
  try {
    http.StreamedResponse res;
    if (token.isNotEmpty) {
      // Private repository: the asset API redirects to a signed link,
      // which must be fetched without the token.
      final req = http.Request('GET', Uri.parse(u.apiUrl))
        ..followRedirects = false
        ..headers.addAll({
          'Accept': 'application/octet-stream',
          'Authorization': 'Bearer $token',
        });
      res = await client.send(req);
      final loc = res.headers['location'];
      if (loc != null) {
        await res.stream.drain<void>();
        res = await client.send(http.Request('GET', Uri.parse(loc)));
      }
    } else {
      res = await client.send(http.Request('GET', Uri.parse(u.webUrl)));
    }
    if (res.statusCode != 200) {
      throw UpdateError('Download failed (${res.statusCode}).');
    }
    final total = res.contentLength ?? 0;
    final f = File(
      '${Directory.systemTemp.path}/DiecastInventory-${u.version}.apk',
    );
    final sink = f.openWrite();
    var got = 0;
    await for (final chunk in res.stream) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) onProgress(got / total);
    }
    await sink.close();
    final r = await OpenFilex.open(
      f.path,
      type: 'application/vnd.android.package-archive',
    );
    if (r.type != ResultType.done) {
      throw UpdateError(
        'Android did not open the installer (${r.message}). '
        'Allow "Install unknown apps" for Diecast Inventory in the phone settings and try again.',
      );
    }
  } finally {
    client.close();
  }
}

class UpdateError implements Exception {
  final String message;
  const UpdateError(this.message);
  @override
  String toString() => message;
}
