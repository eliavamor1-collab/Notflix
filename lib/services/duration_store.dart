/// Durations learned from actual playback.
///
/// The catalog is a read-only asset, so a duration read from the player is
/// persisted through [LibraryController] and exposed here for the cards,
/// which build outside the library's widget tree.
abstract final class DurationStore {
  static final Map<String, String> _values = <String, String>{};

  /// `H:MM:SS` for [videoId], or null when it has not been played yet.
  static String? of(String videoId) => _values[videoId];

  static void load(Map<String, String> values) {
    _values
      ..clear()
      ..addAll(values);
  }

  static void put(String videoId, String value) {
    if (videoId.isEmpty || value.isEmpty) return;
    _values[videoId] = value;
  }
}
