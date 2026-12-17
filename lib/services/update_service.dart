import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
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

  /// True when the release actually ships an APK to download.
  static bool hasApk(UpdateInfo update) =>
      Uri.tryParse(update.downloadUrl)?.path.toLowerCase().endsWith('.apk') ??
      false;

  /// Downloads the release APK into the cache directory.
  ///
  /// [onProgress] receives 0..1 while the bytes arrive. The file is deleted
  /// by the caller once the system installer has taken it.
  static Future<File> downloadApk(
    UpdateInfo update, {
    void Function(double progress)? onProgress,
  }) async {
    // The cache directory comes from our own Kotlin side: path_provider's
    // Android implementation goes through JNI, which fails on some devices.
    final cachePath = await updateChannel.invokeMethod<String>('cacheDir');
    if (cachePath == null || cachePath.isEmpty) {
      throw const UpdateException('לא נמצאה תיקיית זיכרון זמנית.');
    }
    final file = File('$cachePath/notflix-update.apk');
    if (await file.exists()) await file.delete();

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(update.downloadUrl));
      request.headers.set('User-Agent', 'Notflix-Drive');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw const UpdateException('ההורדה נכשלה. נסה שוב.');
      }
      final total = response.contentLength;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }
      if (total <= 0) onProgress?.call(1);
      return file;
    } finally {
      client.close();
    }
  }

  /// Channel to the installer code in MainActivity.
  static const MethodChannel updateChannel = MethodChannel(
    'com.eliav.notflix/update',
  );

  /// Deletes a downloaded update that is no longer needed.
  ///
  /// Installing restarts the app, so the "delete on resume" of the dialog was
  /// lost with the old process; this runs on the next launch instead.
  static Future<void> clearDownloadedApk() async {
    try {
      final cachePath = await updateChannel.invokeMethod<String>('cacheDir');
      if (cachePath == null || cachePath.isEmpty) return;
      final file = File('$cachePath/notflix-update.apk');
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Nothing to clean up.
    }
  }

  /// Hands the APK to the system installer.
  ///
  /// Android always asks the user to confirm an install of a sideloaded app
  /// (unless the app is a device owner), so this opens that one dialog.
  static Future<void> installApk(File apk) async {
    final String? outcome;
    try {
      outcome = await updateChannel.invokeMethod<String>(
        'installApk',
        <String, String>{'path': apk.path},
      );
    } on PlatformException catch (error) {
      throw UpdateException(error.message ?? error.code);
    }
    switch (outcome) {
      case 'started':
        return;
      case 'permission':
        throw const UpdateException(
          'אשר ל-Notflix להתקין אפליקציות, ואז נסה שוב.',
        );
      default:
        throw const UpdateException('לא הצלחתי לפתוח את המתקין.');
    }
  }
}

/// A failure the update dialog can show as-is.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
