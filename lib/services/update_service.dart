import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import '../app_info.dart';

/// A newer build that the user must install before using the app.
class UpdateInfo {
  const UpdateInfo({
    required this.latestVersion,
    required this.installedVersion,
    required this.downloadUrl,
    required this.notes,
  });

  final String latestVersion;
  final String installedVersion;
  final String downloadUrl;
  final String notes;
}

/// Checks the GitHub releases of this project for a newer build.
///
/// The check reads `https://api.github.com/repos/<owner>/<repo>/releases/latest`:
/// - `tag_name` is the version, with or without a leading `v` (`v3.4.0`).
/// - an `.apk` asset is the download; without one the release page is opened.
/// - the release body's first line is shown as the notes.
///
/// Publishing an update is then: `git tag v3.4.0 && git push --tags` and
/// `gh release create v3.4.0 --notes "..." [app-release.apk]`.
///
/// Any failure (offline, rate limit, no releases yet) means "no update", so
/// the app never blocks itself because of the network.
class UpdateService {
  UpdateService._();

  static const String _owner = 'eliavamor1-collab';
  static const String _repo = 'Notflix';

  /// The installed version name, without the build number.
  static Future<String> installedVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return appVersion.split('+').first;
    }
  }

  /// The pending update, or null when the app is up to date.
  static Future<UpdateInfo?> check() async {
    final installed = await installedVersion();
    try {
      final client = HttpClient();
      final uri = Uri.https(
        'api.github.com',
        '/repos/$_owner/$_repo/releases/latest',
      );
      final request = await client.getUrl(uri);
      request.headers
        ..set('Accept', 'application/vnd.github+json')
        ..set('User-Agent', 'Notflix-Drive');
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final body = await response.transform(utf8.decoder).join();
      client.close();
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      return parseRelease(decoded, installed);
    } catch (_) {
      return null;
    }
  }

  /// Turns one GitHub release payload into an [UpdateInfo], or null when the
  /// release is not newer than [installed].
  static UpdateInfo? parseRelease(
    Map<String, dynamic> release,
    String installed,
  ) {
    final latest = (release['tag_name'] ?? '')
        .toString()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .trim();
    if (latest.isEmpty) return null;
    if (compareVersions(latest, installed) <= 0) return null;

    var downloadUrl = '';
    final assets = release['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = (asset['name'] ?? '').toString().toLowerCase();
        if (!name.endsWith('.apk')) continue;
        downloadUrl = (asset['browser_download_url'] ?? '').toString();
        if (downloadUrl.isNotEmpty) break;
      }
    }
    if (downloadUrl.isEmpty) {
      downloadUrl = (release['html_url'] ?? '').toString();
    }
    if (downloadUrl.isEmpty) return null;

    return UpdateInfo(
      latestVersion: latest,
      installedVersion: installed,
      downloadUrl: downloadUrl,
      notes: firstLine((release['body'] ?? '').toString()),
    );
  }

  /// The first meaningful line of a release body.
  static String firstLine(String body) {
    for (final line in body.split(RegExp(r'\r?\n'))) {
      final trimmed = line.replaceAll(RegExp(r'^[\s#*\-]+'), '').trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  /// Compares dotted versions: negative when [a] is older than [b].
  ///
  /// Missing parts count as zero, so `3.3` equals `3.3.0` and is older
  /// than `3.3.1`.
  static int compareVersions(String a, String b) {
    List<int> parse(String value) => value
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^\d]'), '')) ?? 0)
        .toList();

    final left = parse(a);
    final right = parse(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l - r;
    }
    return 0;
  }
}
