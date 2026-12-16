import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/drive_link_service.dart';

void main() {
  group('DriveLinkService.parseDriveLink', () {
    const fileId = '1a2B3c4D5e6F7g8H9i0J';

    test('parses a standard file view URL', () {
      final parsed = DriveLinkService.parseDriveLink(
        'https://drive.google.com/file/d/$fileId/view?usp=sharing',
      );

      expect(parsed?.fileId, fileId);
      expect(parsed?.resourceKey, isNull);
    });

    test('parses open?id links and retains the resource key', () {
      final parsed = DriveLinkService.parseDriveLink(
        'https://drive.google.com/open?id=$fileId&resourcekey=0-abc123',
      );

      expect(parsed?.fileId, fileId);
      expect(parsed?.resourceKey, '0-abc123');
    });

    test('parses uc?id links', () {
      final parsed = DriveLinkService.parseDriveLink(
        'https://drive.google.com/uc?export=download&id=$fileId',
      );

      expect(parsed?.fileId, fileId);
    });

    test('accepts a raw file ID', () {
      expect(DriveLinkService.parseDriveLink(fileId)?.fileId, fileId);
    });

    test('rejects non-Drive hosts and non-HTTPS links', () {
      expect(
        DriveLinkService.parseDriveLink('https://example.com/file/d/$fileId'),
        isNull,
      );
      expect(
        DriveLinkService.parseDriveLink(
          'http://drive.google.com/file/d/$fileId/view',
        ),
        isNull,
      );
    });

    test('rejects folder links without a file ID', () {
      expect(
        DriveLinkService.parseDriveLink(
          'https://drive.google.com/drive/folders/$fileId',
        ),
        isNull,
      );
    });
  });

  test('rejects spoofed gdplayer URLs', () {
    expect(
      DriveLinkService.parseDriveLink('https://evil.example/?x=gdplayer.to'),
      isNull,
    );
    expect(
      DriveLinkService.parseDriveLink('http://gdplayer.to/embed/?abc'),
      isNull,
    );
    expect(
      DriveLinkService.parseDriveLink('https://gdplayer.to.evil.test/embed/?a'),
      isNull,
    );
    expect(
      DriveLinkService.parseDriveLink(
        'https://gdplayer.to/embed/?token',
      )?.isEmbedUrl,
      isTrue,
    );
  });

  group('DriveLinkService.buildDriveViewUrl', () {
    test('builds the canonical Drive view URL', () {
      const parsed = ParsedDriveLink(fileId: '1a2B3c4D5e6F7g8H9i0J');
      expect(
        DriveLinkService.buildDriveViewUrl(parsed),
        'https://drive.google.com/file/d/1a2B3c4D5e6F7g8H9i0J/view',
      );
    });

    test('keeps the resource key for restricted files', () {
      const parsed = ParsedDriveLink(
        fileId: '1a2B3c4D5e6F7g8H9i0J',
        resourceKey: '0-abc123',
      );
      final view = Uri.parse(DriveLinkService.buildDriveViewUrl(parsed));

      expect(view.path, '/file/d/1a2B3c4D5e6F7g8H9i0J/view');
      expect(view.queryParameters['resourcekey'], '0-abc123');
    });
  });
}
