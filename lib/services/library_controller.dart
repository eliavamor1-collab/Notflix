import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'duration_store.dart';

/// Persisted user library: "My List" favorites and recently watched titles.
class LibraryController extends ChangeNotifier {
  LibraryController._(this._preferences);

  static const String _favoritesKey = 'library.favorites.v1';
  static const String _recentKey = 'library.recent.v1';
  static const String _searchesKey = 'library.searches.v1';
  static const String _accountKey = 'library.account.v1';
  static const String _accountPhotoKey = 'library.account.photo.v1';
  static const String _subtitlesKey = 'library.subtitles.v1';
  static const String _durationsKey = 'library.durations.v1';
  static const int _maxRecent = 20;
  static const int _maxSearches = 8;

  final SharedPreferences? _preferences;
  final Set<String> _favoriteIds = <String>{};
  final List<String> _recentIds = <String>[];
  final List<String> _recentSearches = <String>[];
  final Map<String, Map<String, Object>> _subtitlePrefs =
      <String, Map<String, Object>>{};
  final Map<String, String> _durations = <String, String>{};
  String _accountName = '';
  String _accountPhoto = '';

  /// Loads the persisted library. Falls back to an empty library when the
  /// platform store is unavailable.
  static Future<LibraryController> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return LibraryController._(preferences)
        .._favoriteIds.addAll(
          preferences.getStringList(_favoritesKey) ?? const <String>[],
        )
        .._recentIds.addAll(
          preferences.getStringList(_recentKey) ?? const <String>[],
        )
        .._recentSearches.addAll(
          preferences.getStringList(_searchesKey) ?? const <String>[],
        )
        .._loadSubtitlePrefs(preferences.getString(_subtitlesKey))
        .._loadDurations(preferences.getString(_durationsKey))
        .._accountName = preferences.getString(_accountKey) ?? ''
        .._accountPhoto = preferences.getString(_accountPhotoKey) ?? '';
    } catch (_) {
      // SharedPreferences is unavailable on some test / preview environments.
      return LibraryController._(null);
    }
  }

  /// Favorite ids in insertion order.
  List<String> get favoriteIds => List<String>.unmodifiable(_favoriteIds);

  /// Recently opened ids, newest first.
  List<String> get recentIds => List<String>.unmodifiable(_recentIds);

  /// Recent search terms, newest first.
  List<String> get recentSearches => List<String>.unmodifiable(_recentSearches);

  /// The identifier typed on the sign-in screen (email or phone), or empty.
  String get accountName => _accountName;

  /// Portrait of the signed-in Google account, or empty for the generic one.
  String get accountPhoto => _accountPhoto;

  /// Remembers the Google avatar next to the account name.
  void setAccountPhoto(String url) {
    final value = url.trim();
    if (value == _accountPhoto) return;
    _accountPhoto = value;
    if (value.isEmpty) {
      _preferences?.remove(_accountPhotoKey).ignore();
    } else {
      _preferences?.setString(_accountPhotoKey, value).ignore();
    }
    notifyListeners();
  }

  /// Remembers who signed in, so the profile can greet them by name.
  void setAccountName(String name) {
    final value = name.trim();
    if (value == _accountName) return;
    _accountName = value;
    if (value.isEmpty) {
      _preferences?.remove(_accountKey).ignore();
    } else {
      _preferences?.setString(_accountKey, value).ignore();
    }
    notifyListeners();
  }

  /// Last chosen subtitle language for [videoId], or null when off.
  String? subtitleLanguage(String videoId) =>
      _subtitlePrefs[videoId]?['lang'] as String?;

  /// Subtitle sync offset in seconds for [videoId] (positive = later).
  double subtitleOffset(String videoId) {
    final value = _subtitlePrefs[videoId]?['offset'];
    return value is num ? value.toDouble() : 0;
  }

  /// Stores the subtitle choice for [videoId]. A null [language] turns
  /// subtitles off and clears the entry.
  void setSubtitlePreferences(
    String videoId, {
    String? language,
    double offset = 0,
  }) {
    if (videoId.isEmpty) return;
    if (language == null || language.isEmpty) {
      if (_subtitlePrefs.remove(videoId) == null) return;
    } else {
      _subtitlePrefs[videoId] = <String, Object>{
        'lang': language,
        'offset': offset,
      };
    }
    notifyListeners();
    _preferences?.setString(_subtitlesKey, jsonEncode(_subtitlePrefs)).ignore();
  }

  /// Remembers the real duration read from the player for [videoId].
  void setDuration(String videoId, String duration) {
    if (videoId.isEmpty || duration.isEmpty) return;
    if (_durations[videoId] == duration) return;
    _durations[videoId] = duration;
    DurationStore.put(videoId, duration);
    notifyListeners();
    _preferences?.setString(_durationsKey, jsonEncode(_durations)).ignore();
  }

  void _loadDurations(String? raw) {
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      decoded.forEach((key, value) {
        if (value is String && value.isNotEmpty) {
          _durations[key] = value;
        }
      });
      DurationStore.load(_durations);
    } catch (_) {
      // Ignore a corrupt duration blob.
    }
  }

  void _loadSubtitlePrefs(String? raw) {
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      decoded.forEach((key, value) {
        if (value is Map<String, dynamic> && value['lang'] is String) {
          _subtitlePrefs[key] = <String, Object>{
            'lang': value['lang'] as String,
            'offset': value['offset'] is num
                ? (value['offset'] as num).toDouble()
                : 0.0,
          };
        }
      });
    } catch (_) {
      // Ignore a corrupt preference blob and start with subtitles off.
    }
  }

  bool get hasFavorites => _favoriteIds.isNotEmpty;
  bool get hasRecent => _recentIds.isNotEmpty;

  bool isFavorite(String id) => _favoriteIds.contains(id);

  /// Adds or removes [id] from "My List". Returns the new favorite state.
  bool toggleFavorite(String id) {
    final added = _favoriteIds.add(id);
    if (!added) {
      _favoriteIds.remove(id);
    }
    notifyListeners();
    _persistFavorites();
    return added;
  }

  /// Marks a title as recently watched (newest first, capped).
  void markWatched(String id) {
    _recentIds
      ..remove(id)
      ..insert(0, id);
    if (_recentIds.length > _maxRecent) {
      _recentIds.removeRange(_maxRecent, _recentIds.length);
    }
    notifyListeners();
    _persistRecent();
  }

  void removeRecent(String id) {
    if (_recentIds.remove(id)) {
      notifyListeners();
      _persistRecent();
    }
  }

  void clearRecent() {
    if (_recentIds.isEmpty) return;
    _recentIds.clear();
    notifyListeners();
    _persistRecent();
  }

  /// Remembers [term] so the search tab can offer it again, newest first.
  void addSearch(String term) {
    final value = term.trim();
    if (value.isEmpty) return;
    _recentSearches
      ..removeWhere((item) => item.toLowerCase() == value.toLowerCase())
      ..insert(0, value);
    if (_recentSearches.length > _maxSearches) {
      _recentSearches.removeRange(_maxSearches, _recentSearches.length);
    }
    notifyListeners();
    _preferences?.setStringList(_searchesKey, _recentSearches).ignore();
  }

  void clearSearches() {
    if (_recentSearches.isEmpty) return;
    _recentSearches.clear();
    notifyListeners();
    _preferences?.remove(_searchesKey).ignore();
  }

  void _persistFavorites() {
    _preferences?.setStringList(_favoritesKey, _favoriteIds.toList()).ignore();
  }

  void _persistRecent() {
    _preferences?.setStringList(_recentKey, _recentIds).ignore();
  }
}

/// Provides the [LibraryController] to the widget tree.
class LibraryScope extends InheritedNotifier<LibraryController> {
  const LibraryScope({
    super.key,
    required LibraryController controller,
    required super.child,
  }) : super(notifier: controller);

  static LibraryController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LibraryScope>();
    assert(scope != null, 'LibraryScope was not found in the widget tree.');
    return scope!.notifier!;
  }
}
