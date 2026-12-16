import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Raised when gdplayer.to cannot create a playback link.
class GdPlayerException implements Exception {
  const GdPlayerException(this.userMessage, {this.detail = ''});

  /// A short, user-facing (Hebrew) explanation.
  final String userMessage;

  /// Technical context (HTTP status, server reply, timeout duration) shown in
  /// the player so failures are diagnosable instead of silent.
  final String detail;

  @override
  String toString() =>
      'GdPlayerException: $userMessage${detail.isEmpty ? '' : ' ($detail)'}';
}

/// Turns a Google Drive share link into a fresh gdplayer.to embed (playback)
/// URL, the same way the form on gdplayer.to does.
///
/// The catalog therefore only needs to store the Drive link, and the playback
/// link is generated on demand instead of being hard-coded.
class GdPlayerService {
  GdPlayerService({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  static const String endpoint = 'https://gdplayer.to/ajax/';
  static const String _origin = 'https://gdplayer.to';
  static const Duration _cacheTtl = Duration(minutes: 10);

  /// One resolver for the whole app so the 10-minute cache actually survives
  /// closing and reopening the player screen.
  static final GdPlayerService shared = GdPlayerService();

  final http.Client _client;
  final Duration timeout;

  final Map<String, _CachedEmbed> _cache = <String, _CachedEmbed>{};

  /// Resolves [driveViewUrl] to a gdplayer embed URL.
  ///
  /// Results are cached for a few minutes per [cacheKey] (normally the Drive
  /// file id). Pass [forceRefresh] to always ask the server again.
  Future<Uri> resolveEmbedUrl(
    String driveViewUrl, {
    String cacheKey = '',
    bool forceRefresh = false,
  }) async {
    final key = cacheKey.trim();
    if (!forceRefresh && key.isNotEmpty) {
      final cached = _cache[key];
      if (cached != null &&
          DateTime.now().difference(cached.createdAt) < _cacheTtl) {
        return cached.url;
      }
    }

    final request = http.MultipartRequest('POST', Uri.parse(endpoint))
      ..headers.addAll(<String, String>{
        'Accept': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
        'Origin': _origin,
        'Referer': '$_origin/',
      })
      ..fields['id'] = driveViewUrl
      ..fields['aid'] = ''
      ..fields['poster'] = ''
      ..fields['action'] = 'createPlayer';

    late final http.Response response;
    try {
      // One deadline for both the headers and the response body: a server
      // that sends headers, then stalls, must not hang the loading screen.
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw GdPlayerException(
        'השרת של GDPlayer לא הגיב בזמן. בדוק את החיבור ונסה שוב.',
        detail: 'פג תוקף לאחר ${timeout.inSeconds} שניות',
      );
    } catch (error) {
      throw GdPlayerException(
        'לא הצלחנו ליצור קישור צפייה. בדוק את החיבור לאינטרנט ונסה שוב.',
        detail: error.toString(),
      );
    }

    if (response.statusCode != 200) {
      throw GdPlayerException(
        'שירות הצפייה החזיר שגיאה (${response.statusCode}). נסה שוב בעוד רגע.',
        detail: 'HTTP ${response.statusCode} · ${response.reasonPhrase ?? ''}',
      );
    }

    final embedUrl = parseEmbedUrl(response.body);
    if (embedUrl == null) {
      final snippet = response.body.replaceAll(RegExp(r'\s+'), ' ').trim();
      throw GdPlayerException(
        'שירות הצפייה לא החזיר קישור תקין. ייתכן שהקישור לדרייב אינו נתמך.',
        detail:
            'תגובת השרת: '
            '${snippet.isEmpty ? '(ריק)' : snippet.substring(0, snippet.length.clamp(0, 180))}',
      );
    }

    if (key.isNotEmpty) {
      _cache[key] = _CachedEmbed(embedUrl, DateTime.now());
    }
    return embedUrl;
  }

  /// Extracts and validates `result.embed_url` from a gdplayer response body.
  static Uri? parseEmbedUrl(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      if (decoded['status'] != 'ok') return null;

      final result = decoded['result'];
      if (result is! Map) return null;

      final embed = result['embed_url'];
      if (embed is! String) return null;

      final uri = Uri.tryParse(embed.trim());
      if (uri == null) return null;
      if (uri.scheme != 'https' || uri.host.toLowerCase() != 'gdplayer.to') {
        return null;
      }
      return uri;
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}

class _CachedEmbed {
  const _CachedEmbed(this.url, this.createdAt);

  final Uri url;
  final DateTime createdAt;
}
