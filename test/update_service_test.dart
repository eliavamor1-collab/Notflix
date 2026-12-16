import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/update_service.dart';

void main() {
  test('compares dotted versions numerically', () {
    expect(UpdateService.compareVersions('3.3', '3.3.0'), 0);
    expect(UpdateService.compareVersions('3.3.1', '3.3.0'), greaterThan(0));
    expect(UpdateService.compareVersions('3.2.9', '3.3'), lessThan(0));
    expect(UpdateService.compareVersions('4.0', '3.9.9'), greaterThan(0));
    expect(UpdateService.compareVersions('10.0', '9.9'), greaterThan(0));
  });

  test('keeps only the first meaningful line of the notes', () {
    expect(UpdateService.firstLine(''), '');
    expect(
      UpdateService.firstLine('## מה חדש\n\n- תיקון נגן\n- עוד'),
      'מה חדש',
    );
    expect(UpdateService.firstLine('\n\n- תיקון נגן'), 'תיקון נגן');
  });

  test('reads a newer release with an APK asset', () {
    final info = UpdateService.parseRelease(<String, dynamic>{
      'tag_name': 'v3.4.0',
      'html_url':
          'https://github.com/eliavamor1-collab/Notflix/releases/tag/v3.4.0',
      'body': '## מה חדש\n- נגן משופר',
      'assets': <dynamic>[
        <String, dynamic>{
          'name': 'app-release.apk',
          'browser_download_url': 'https://example.com/app.apk',
        },
      ],
    }, '3.3.1');

    expect(info, isNotNull);
    expect(info!.latestVersion, '3.4.0');
    expect(info.installedVersion, '3.3.1');
    expect(info.downloadUrl, 'https://example.com/app.apk');
    expect(info.notes, 'מה חדש');
  });

  test('falls back to the release page without an APK asset', () {
    final info = UpdateService.parseRelease(<String, dynamic>{
      'tag_name': 'v3.4.0',
      'html_url':
          'https://github.com/eliavamor1-collab/Notflix/releases/tag/v3.4.0',
      'assets': <dynamic>[],
    }, '3.3.1');

    expect(info?.downloadUrl, contains('releases/tag/v3.4.0'));
  });

  test('ignores the same or an older release', () {
    expect(
      UpdateService.parseRelease(<String, dynamic>{
        'tag_name': 'v3.3.1',
        'html_url': 'https://example.com',
      }, '3.3.1'),
      isNull,
    );
    expect(
      UpdateService.parseRelease(<String, dynamic>{
        'tag_name': 'v3.2.0',
        'html_url': 'https://example.com',
      }, '3.3.1'),
      isNull,
    );
  });

  test('ignores a broken payload', () {
    expect(UpdateService.parseRelease(<String, dynamic>{}, '3.3.1'), isNull);
    expect(
      UpdateService.parseRelease(<String, dynamic>{
        'tag_name': 'v9.0.0',
      }, '3.3.1'),
      isNull,
    );
  });
}
