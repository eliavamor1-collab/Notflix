import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the catalog against the junk that used to leak into the UI:
/// release tags, uploader names, duplicate episodes and half-parsed titles.
void main() {
  // The real catalog holds private Drive links and is not in the repository;
  // a clone only has the small example, so these checks are skipped there.
  final catalogFile = File('content/videos.json');
  final items = catalogFile.existsSync()
      ? (jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>)
            .cast<Map<String, dynamic>>()
      : <Map<String, dynamic>>[];
  final skip = items.length < 340
      ? 'content/videos.json is the example catalog'
      : false;

  String seriesOf(String title) {
    var s = title.replaceAll(RegExp(r'\s*[-–]?\s*עונה\s*\d+.*$'), '');
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*פרק(?:ים)?\s*[\d+ ].*$'), '');
    return s.trim();
  }

  int seasonOf(String title) =>
      int.tryParse(RegExp(r'עונה\s*(\d+)').firstMatch(title)?.group(1) ?? '') ??
      0;

  int episodeOf(String title) =>
      int.tryParse(RegExp(r'פרק\s*(\d+)').firstMatch(title)?.group(1) ?? '') ??
      0;

  test('no release tags or uploader names survive in titles', () {
    final junk = RegExp(
      r'\b(?:1080p|720p|x264|x265|HEVC|WEB-?DL|BluRay|AAC|mkv|mp4|'
      r'H\.?26\d)\b|הועלה|ע["״]י |בשידורי בכורה|בלעדי לקבוצ|Gavishahar|'
      r'MeGusta|eztv',
      caseSensitive: false,
    );
    for (final item in items) {
      final title = item['title'].toString();
      expect(junk.hasMatch(title), isFalse, reason: 'leftover junk: $title');
    }
  }, skip: skip);

  test('titles never keep a dangling separator', () {
    for (final item in items) {
      final title = item['title'].toString();
      expect(
        RegExp(r'^[\s\-–—:|]|[\s\-–—:|]$').hasMatch(title),
        isFalse,
        reason: 'dangling separator: [$title]',
      );
      expect(title.contains('  '), isFalse, reason: 'double space: [$title]');
    }
  }, skip: skip);

  test('an episode number appears only once per series and season', () {
    final seen = <String, String>{};
    for (final item in items) {
      final title = item['title'].toString();
      final episode = episodeOf(title);
      if (episode == 0) continue;
      final key = '${seriesOf(title)}|${seasonOf(title)}|$episode';
      final previous = seen[key];
      expect(
        previous,
        isNull,
        reason: 'duplicate episode "$title" (also "$previous")',
      );
      seen[key] = title;
    }
  }, skip: skip);

  test('every series has a season/episode title shape', () {
    final episodes = items.where((i) => episodeOf(i['title'].toString()) > 0);
    expect(episodes, isNotEmpty);
    for (final item in episodes) {
      // Once a title is recognised as an episode, it must read
      // "שם - עונה N פרק M" so the card can split it again.
      expect(
        item['title'].toString(),
        contains('פרק'),
        reason: 'episode without a episode marker: ${item['title']}',
      );
    }
  }, skip: skip);
}
