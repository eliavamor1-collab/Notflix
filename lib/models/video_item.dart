/// A single title in the Notflix-style catalog.
class VideoItem {
  const VideoItem({
    required this.id,
    required this.title,
    required this.driveLink,
    this.thumbnailAsset = '',
    this.thumbnailUrl = '',
    this.backdropUrl = '',
    this.description = '',
    this.duration = '',
    this.category = 'ללא קטגוריה',
    this.year,
    this.isFeatured = false,
    this.versions = const <VideoVersion>[],
  });

  /// Builds a video from a JSON map, tolerating missing optional fields.
  factory VideoItem.fromJson(Map<String, dynamic> json) {
    final yearValue = json['year'];

    return VideoItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'ללא שם').toString(),
      driveLink: (json['driveLink'] ?? '').toString(),
      thumbnailAsset: (json['thumbnailAsset'] ?? '').toString(),
      thumbnailUrl: (json['thumbnailUrl'] ?? '').toString().trim(),
      backdropUrl: (json['backdropUrl'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString(),
      duration: (json['duration'] ?? '').toString(),
      category: (json['category'] ?? '').toString().trim().isEmpty
          ? 'ללא קטגוריה'
          : json['category'].toString(),
      year: yearValue is int
          ? yearValue
          : int.tryParse(yearValue?.toString() ?? ''),
      isFeatured: json['featured'] == true,
      versions: (json['versions'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(VideoVersion.fromJson)
          .where((v) => v.driveLink.isNotEmpty)
          .toList(growable: false),
    );
  }

  final String id;
  final String title;
  final String driveLink;

  /// Path to a bundled image, used when [thumbnailUrl] is empty.
  final String thumbnailAsset;

  /// Optional HTTP(S) image URL, streamed directly instead of a bundled asset.
  final String thumbnailUrl;

  /// Wide landscape artwork (16:9) used by the billboard and details header,
  /// where a portrait poster would be cropped to just its top half.
  final String backdropUrl;

  final String description;
  final String duration;
  final String category;
  final int? year;
  final bool isFeatured;

  /// Alternative cuts/audio versions of the same film (dubbed/subtitled
  /// copies). The primary source is [driveLink]; these appear as switchable
  /// sources in the player's subtitle/source sheet.
  final List<VideoVersion> versions;

  /// Human-readable duration, never empty.
  String get displayDuration => duration.isEmpty ? '—' : duration;

  /// Shorter name for cards: drops the season/episode tail that is already
  /// shown by [episodeLabel] on the artwork.
  String get displayTitle {
    if (episodeLabel == null) return title;
    var result = title.replaceAll(RegExp(r'\s*[-–]\s*עונה\s*\d+.*$'), '');
    result = result.replaceAll(RegExp(r'\s*[-–]\s*פרק(?:ים)?\s*\d+.*$'), '');
    result = result.replaceAll(RegExp(r'\s*ע\s*\d+\s*פ\s*\d+.*$'), '');
    result = result.replaceAll(RegExp(r'\s*עונה\s*\d+.*$'), '');
    result = result.replaceAll(RegExp(r'\s*פרק(?:ים)?\s*\d+.*$'), '');
    final trimmed = result.trim();
    return trimmed.isEmpty ? title : trimmed;
  }

  /// "פרק 3" / "פרקים 1+2" for episodic titles, null for standalone movies.
  String? get episodeLabel {
    for (final pattern in <RegExp>[
      RegExp(r'פרקים\s*(\d+(?:\s*[+\-]\s*\d+)*)'),
      RegExp(r'פרק\s*(\d+(?:\s*[+\-]\s*\d+)*)'),
    ]) {
      final match = pattern.firstMatch(title);
      if (match != null) {
        final number = match.group(1)!.replaceAll(RegExp(r'\s+'), '');
        return number.contains('+') || number.contains('-')
            ? 'פרקים $number'
            : 'פרק $number';
      }
    }

    // Compact Hebrew notation such as "ע1פ5" or "עונה 2 פ 7".
    final compact = RegExp(r'ע(?:ונה)?\s*(\d+)\s*פ\s*(\d+)').firstMatch(title);
    if (compact != null) return 'פרק ${compact.group(2)}';

    return null;
  }

  /// "עונה 2" when the title carries a season number, otherwise null.
  String? get seasonLabel {
    final match = RegExp(r'עונה\s*(\d+)').firstMatch(title);
    return match == null ? null : 'עונה ${match.group(1)}';
  }

  /// Season number carried by the title, 0 when it has none.
  int get seasonNumber =>
      int.tryParse(RegExp(r'עונה\s*(\d+)').firstMatch(title)?.group(1) ?? '') ??
      0;

  /// First episode number carried by the title, 0 when it has none.
  int get episodeNumber =>
      int.tryParse(
        RegExp(r'פרק(?:ים)?\s*(\d+)').firstMatch(title)?.group(1) ?? '',
      ) ??
      0;

  /// Chronological order inside one series: season, then episode.
  ///
  /// Ties keep the catalog order (a plain [List.sort] would shuffle rows that
  /// were deliberately curated).
  static int compareEpisodes(VideoItem a, VideoItem b) {
    final season = a.seasonNumber.compareTo(b.seasonNumber);
    if (season != 0) return season;
    return a.episodeNumber.compareTo(b.episodeNumber);
  }

  /// Short label for an episode card in a series view: "עונה 2 פרק 7" instead
  /// of repeating the show name that is already in the screen header.
  String get episodeCardTitle {
    if (episodeLabel == null) return title;
    final season = seasonLabel;
    if (season == null) return displayTitle;
    return '$season • $episodeLabel';
  }

  /// One-line heading for the player: "שם - עונה 1 פרק 4" for an episode.
  String get playbackTitle {
    if (episodeLabel == null) return title;
    final tail = <String?>[
      seasonLabel,
      episodeLabel,
    ].whereType<String>().join(' ');
    return tail.isEmpty ? displayTitle : '$displayTitle - $tail';
  }

  /// True when this title has an image to display (local or remote).
  bool get hasArtwork => thumbnailUrl.isNotEmpty || thumbnailAsset.isNotEmpty;

  /// True when [thumbnailUrl] is a usable HTTP(S) URL.
  bool get hasRemoteArtwork {
    if (thumbnailUrl.isEmpty) return false;
    final uri = Uri.tryParse(thumbnailUrl);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// True when the title has enough metadata to render the info row.
  bool get hasMetadata =>
      category.isNotEmpty || duration.isNotEmpty || year != null;

  /// Case-insensitive match against title, category and description.
  bool matches(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;

    return title.toLowerCase().contains(needle) ||
        category.toLowerCase().contains(needle) ||
        description.toLowerCase().contains(needle) ||
        (year?.toString().contains(needle) ?? false);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'driveLink': driveLink,
    'thumbnailAsset': thumbnailAsset,
    if (thumbnailUrl.isNotEmpty) 'thumbnailUrl': thumbnailUrl,
    if (backdropUrl.isNotEmpty) 'backdropUrl': backdropUrl,
    'description': description,
    'duration': duration,
    'category': category,
    if (year != null) 'year': year,
    if (isFeatured) 'featured': true,
    if (versions.isNotEmpty)
      'versions': versions.map((v) => v.toJson()).toList(),
  };
}

/// An alternative source for one film: a different audio/cut file, optionally
/// carrying its own external subtitle file.
class VideoVersion {
  const VideoVersion({
    required this.label,
    required this.driveLink,
    this.duration = '',
    this.subtitleStatus = '',
    this.subtitleUrl = '',
  });

  factory VideoVersion.fromJson(Map<String, dynamic> json) {
    return VideoVersion(
      label: (json['label'] ?? 'גרסה').toString().trim(),
      driveLink: (json['driveLink'] ?? '').toString().trim(),
      duration: (json['duration'] ?? '').toString().trim(),
      subtitleStatus: (json['subtitleStatus'] ?? '').toString().trim(),
      subtitleUrl: (json['subtitleUrl'] ?? '').toString().trim(),
    );
  }

  final String label;
  final String driveLink;
  final String duration;
  final String subtitleStatus;
  final String subtitleUrl;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'label': label,
    'driveLink': driveLink,
    if (duration.isNotEmpty) 'duration': duration,
    if (subtitleStatus.isNotEmpty) 'subtitleStatus': subtitleStatus,
    if (subtitleUrl.isNotEmpty) 'subtitleUrl': subtitleUrl,
  };
}
