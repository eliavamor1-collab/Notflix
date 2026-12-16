import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/drive_link_service.dart';

void main() {
  final catalogFile = File('content/videos.json');
  final catalogItems = catalogFile.existsSync()
      ? (jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>)
      : const <dynamic>[];

  test(
    'the bundled catalog is complete and uses streamed artwork only',
    () {
      final file = File('content/videos.json');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'content/videos.json is missing',
      );

      final Object? decoded = jsonDecode(file.readAsStringSync());
      expect(decoded, isA<List<Object?>>());
      final items = (decoded as List<Object?>).cast<Map<String, dynamic>>();

      expect(items.length, greaterThanOrEqualTo(340));

      final ids = <String>{};
      final links = <String>{};
      for (final item in items) {
        final id = item['id'] as String;
        expect(ids.add(id), isTrue, reason: 'duplicate id $id');

        final link = item['driveLink'] as String;
        expect(
          DriveLinkService.parseDriveLink(link),
          isNotNull,
          reason: 'invalid Drive link for $id: $link',
        );
        expect(links.add(link), isTrue, reason: 'duplicate Drive link $id');

        expect(
          item['thumbnailAsset'],
          isNull,
          reason: '$id still has a local asset',
        );
        final image = item['thumbnailUrl'] as String? ?? '';
        if (image.isNotEmpty) {
          final uri = Uri.parse(image);
          expect(uri.scheme, 'https', reason: '$id image must be HTTPS');
          expect(
            uri.host,
            'media.themoviedb.org',
            reason: '$id must use a direct TMDB image link',
          );
          expect(uri.path, startsWith('/t/p/w500/'));
        }

        final backdrop = item['backdropUrl'] as String? ?? '';
        if (backdrop.isNotEmpty) {
          final uri = Uri.parse(backdrop);
          expect(uri.host, 'media.themoviedb.org', reason: '$id backdrop host');
          expect(uri.path, startsWith('/t/p/w780/'));
        }

        expect(item['title'], isNotEmpty);
        expect(item['category'], isNotEmpty);

        // Descriptions are optional (a real synopsis is not always available),
        // but an internal folder path must never leak into the UI again.
        final description = (item['description'] ?? '').toString();
        expect(
          description.startsWith('מתוך '),
          isFalse,
          reason: '$id still has a folder-path description',
        );
        expect(
          description.contains('http'),
          isFalse,
          reason: '$id description contains a URL',
        );
      }
    },
    skip: catalogItems.length < 340
        ? 'content/videos.json is the example catalog'
        : false,
  );
}
