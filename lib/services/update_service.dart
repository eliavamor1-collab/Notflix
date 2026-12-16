import 'package:firebase_remote_config/firebase_remote_config.dart';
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

/// Checks Firebase Remote Config for a newer build.
///
/// Remote Config keys (set them in the console when you publish a release):
/// - `notflix_latest_version`: the version name that must be installed,
///   for example `3.4.0`.
/// - `notflix_update_url`: where the APK can be downloaded.
/// - `notflix_update_notes`: one line shown in the dialog.
///
/// Anything missing or unreachable simply means "no update", so the app
/// never blocks itself because of a network problem.
class UpdateService {
  UpdateService._();

  static const String _versionKey = 'notflix_latest_version';
  static const String _urlKey = 'notflix_update_url';
  static const String _notesKey = 'notflix_update_notes';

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
    try {
      final remote = FirebaseRemoteConfig.instance;
      await remote.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 6),
          minimumFetchInterval: const Duration(minutes: 5),
        ),
      );
      await remote.setDefaults(<String, dynamic>{
        _versionKey: appVersion.split('+').first,
        _urlKey: '',
        _notesKey: '',
      });
      await remote.fetchAndActivate();

      final latest = remote.getString(_versionKey).trim();
      final url = remote.getString(_urlKey).trim();
      if (latest.isEmpty || url.isEmpty) return null;

      final installed = await installedVersion();
      if (compareVersions(latest, installed) <= 0) return null;

      return UpdateInfo(
        latestVersion: latest,
        installedVersion: installed,
        downloadUrl: url,
        notes: remote.getString(_notesKey).trim(),
      );
    } catch (_) {
      return null;
    }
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
