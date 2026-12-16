import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/gdplayer_service.dart';

void main() {
  group('GdPlayerService.parseEmbedUrl', () {
    test('reads result.embed_url from a successful response', () {
      const body =
          '{"status":"ok","message":"","result":{'
          '"embed_url":"https://gdplayer.to/embed/?ZXdvcmxkLHRva2Vu",'
          '"download_url":"https://gdplayer.to/download/?abc",'
          '"request_url":"https://gdplayer.to/embed2/?host=gdrive&id=abc"}}';

      final uri = GdPlayerService.parseEmbedUrl(body);

      expect(uri, isNotNull);
      expect(uri!.host, 'gdplayer.to');
      expect(uri.path, '/embed/');
      expect(uri.query, 'ZXdvcmxkLHRva2Vu');
    });

    test('returns null when the service reports an error status', () {
      const body = '{"status":"error","message":"Invalid URL","result":{}}';
      expect(GdPlayerService.parseEmbedUrl(body), isNull);
    });

    test('rejects embed URLs from other hosts', () {
      const body =
          '{"status":"ok","result":{'
          '"embed_url":"https://evil.example/embed/?token"}}';
      expect(GdPlayerService.parseEmbedUrl(body), isNull);
    });

    test('returns null for non-JSON or malformed payloads', () {
      expect(GdPlayerService.parseEmbedUrl('<html></html>'), isNull);
      expect(GdPlayerService.parseEmbedUrl('{"status":"ok"}'), isNull);
      expect(
        GdPlayerService.parseEmbedUrl('{"status":"ok","result":[]}'),
        isNull,
      );
    });
  });
}
