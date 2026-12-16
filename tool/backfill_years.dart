// Fills a title's missing year from its series synopsis (Wikipedia intro).
//
// Most of the catalog came from Drive folders that carry no year, and the
// synopsis cache is the only reliable place the year still survives
// ("...סדרת טלוויזיה ישראלית משנת 2018...").
//
// Run with: dart run tool/backfill_years.dart [--apply]
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final apply = args.contains('--apply');
  final items =
      (jsonDecode(File('content/videos.json').readAsStringSync())
              as List<dynamic>)
          .cast<Map<String, dynamic>>();
  final cache =
      jsonDecode(File('tool/synopsis_cache.json').readAsStringSync())
          as Map<String, dynamic>;

  var filled = 0;
  final byYear = <int, int>{};
  final sampleByYear = <int, String>{};
  for (final item in items) {
    if (item['year'] != null) continue;
    final name = _seriesName((item['title'] ?? '').toString());
    final synopsis = (cache[name] ?? '').toString();
    if (synopsis.isEmpty) continue;
    final year = _firstYear(synopsis);
    if (year == null) continue;
    item['year'] = year;
    byYear[year] = (byYear[year] ?? 0) + 1;
    sampleByYear.putIfAbsent(year, () => name);
    filled++;
  }

  stdout.writeln('years filled: $filled');
  final years = byYear.keys.toList()..sort();
  for (final year in years) {
    stdout.writeln('  $year: ${byYear[year]}  (${sampleByYear[year]})');
  }
  if (apply) {
    File(
      'content/videos.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(items));
    stdout.writeln('written ${items.length} entries');
  }
}

/// The show a title belongs to: everything before its season/episode tail.
String _seriesName(String title) {
  var s = title;
  s = s.replaceAll(RegExp(r'\s*[-–]?\s*עונה\s*\d+.*$'), '');
  s = s.replaceAll(RegExp(r'\s*[-–]?\s*פרק(?:ים)?\s*[\d+ ].*$'), '');
  s = s.replaceAll(RegExp(r'\s*[-–]?\s*ע\s*\d+\s*פ\s*\d+.*$'), '');
  s = s.replaceAll(RegExp(r'\s*[-–]?\s*חלק\s*[\d+ ].*$'), '');
  return s.trim().replaceAll(RegExp(r'[\s\-–]+$'), '');
}

/// The first plausible release year in a synopsis.
///
/// Only the opening sentence is trusted: later sentences often mention the
/// older film or book a show was based on ("מבוסס על הסרט משנת 1985") and
/// that year would be flatly wrong.
int? _firstYear(String text) {
  final dot = text.indexOf('.');
  final head = dot > 0 ? text.substring(0, dot) : text;
  for (final match in RegExp(
    r'(?<!\d)(19\d{2}|20[0-2]\d)(?!\d)',
  ).allMatches(head)) {
    final year = int.parse(match.group(1)!);
    if (year >= 1920 && year <= 2026) return year;
  }
  return null;
}
