import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/video_item.dart';

/// Loads and queries the local catalog stored in `content/movies.json` and
/// `content/series.json`.
///
/// The catalog is loaded once and then cached for the lifetime of the app.
class VideoCatalog {
  VideoCatalog._();

  /// The two halves of the catalog: standalone films first, then episodes.
  static const List<String> _catalogAssets = <String>[
    'content/movies.json',
    'content/series.json',
  ];

  static List<VideoItem> _cachedVideos = const <VideoItem>[];
  static bool _isLoaded = false;
  static List<String> _cachedCategories = const <String>[];
  static final Map<String, List<VideoItem>> _videosByCategory =
      <String, List<VideoItem>>{};
  static final Map<String, VideoItem> _videosById = <String, VideoItem>{};

  /// Loads the catalog from the bundled JSON files.
  ///
  /// Throws a [FormatException] when a file cannot be read or parsed so the
  /// UI can show a meaningful error instead of an empty library.
  static Future<List<VideoItem>> loadVideos({bool forceReload = false}) async {
    if (_isLoaded && !forceReload) {
      return _cachedVideos;
    }

    final decoded = <Object?>[];
    for (final asset in _catalogAssets) {
      final String rawJson;
      try {
        rawJson = await rootBundle.loadString(asset);
      } catch (error) {
        throw FormatException('לא ניתן לקרוא את קובץ הקטלוג: $error');
      }

      final Object? part;
      try {
        part = jsonDecode(rawJson);
      } catch (error) {
        throw FormatException('קובץ הקטלוג אינו בפורמט JSON תקין: $error');
      }

      if (part is! List) {
        throw const FormatException('קובץ הקטלוג חייב להכיל רשימת סרטונים.');
      }
      decoded.addAll(part);
    }

    final videos = decoded
        .whereType<Map<String, dynamic>>()
        .map(VideoItem.fromJson)
        .where((video) => video.id.isNotEmpty && video.title.isNotEmpty)
        .toList(growable: false);

    _cachedVideos = videos;
    _rebuildIndexes();
    _isLoaded = true;
    return _cachedVideos;
  }

  static void _rebuildIndexes() {
    _videosById.clear();
    for (final video in _cachedVideos) {
      _videosById[video.id] = video;
    }
    _videosByCategory.clear();
    final categories = <String>[];
    for (final video in _cachedVideos) {
      if (video.category.isEmpty || categories.contains(video.category)) {
        continue;
      }
      categories.add(video.category);
    }
    _cachedCategories = List<String>.unmodifiable(categories);
    for (final category in categories) {
      final items = <(int, VideoItem)>[
        for (var i = 0; i < _cachedVideos.length; i++)
          if (_cachedVideos[i].category == category) (i, _cachedVideos[i]),
      ];
      // Episodes inside a shelf must read 1, 2, 3… and season by season; the
      // original index keeps hand-curated movie rows in their chosen order.
      items.sort((a, b) {
        final byEpisode = VideoItem.compareEpisodes(a.$2, b.$2);
        if (byEpisode != 0) return byEpisode;
        return a.$1.compareTo(b.$1);
      });
      _videosByCategory[category] = List<VideoItem>.unmodifiable(
        items.map((entry) => entry.$2),
      );
    }
  }

  /// All loaded videos.
  static List<VideoItem> get allVideos => _cachedVideos;

  /// The billboard title. Prefers an explicitly featured video.
  static VideoItem? get featuredVideo {
    if (_cachedVideos.isEmpty) return null;
    for (final video in _cachedVideos) {
      if (video.isFeatured) return video;
    }
    return _cachedVideos.first;
  }

  static VideoItem? findById(String id) => _videosById[id];

  static List<VideoItem> getByCategory(String category) =>
      _videosByCategory[category] ?? const <VideoItem>[];

  /// Categories in catalog order, without duplicates.
  static List<String> getAllCategories() => _cachedCategories;

  /// All videos that match [query], best matches first.
  static List<VideoItem> search(String query) {
    if (query.trim().isEmpty) return const <VideoItem>[];

    final needle = query.toLowerCase();
    // Decorate with the catalog position so ties keep the curated order:
    // episodes stay 1, 2, 3... instead of sorting as 1, 10, 100...
    final indexed = _cachedVideos.asMap().entries.where((entry) {
      return entry.value.matches(query);
    }).toList();

    indexed.sort((a, b) {
      final aStarts = a.value.title.toLowerCase().startsWith(needle);
      final bStarts = b.value.title.toLowerCase().startsWith(needle);
      if (aStarts != bStarts) return aStarts ? -1 : 1;
      return a.key.compareTo(b.key);
    });

    return indexed.map((entry) => entry.value).toList(growable: false);
  }

  /// Titles related to [video]: only its own category, so "עוד כמו זה"
  /// never shows unrelated movies just to fill the row.
  static List<VideoItem> relatedTo(VideoItem video, {int limit = 10}) {
    return _cachedVideos
        .where((item) => item.id != video.id && item.category == video.category)
        .take(limit)
        .toList(growable: false);
  }

  /// Clears the cache. Useful before a forced reload.
  static void clearCache() {
    _cachedVideos = const <VideoItem>[];
    _cachedCategories = const <String>[];
    _videosById.clear();
    _videosByCategory.clear();
    _isLoaded = false;
  }
}
