// Read-only audit of the catalog: series sizes, cross-series duplicates,
// leftover junk in titles and descriptions.
//
// dart run tool/audit_catalog.dart [path]
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final path = args.isNotEmpty ? args.first : 'content/videos.json';
  final items = (jsonDecode(File(path).readAsStringSync()) as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final out = StringBuffer();
  out.writeln('entries: ${items.length}');

  String seriesOf(Map<String, dynamic> item) {
    var s = (item['title'] ?? '').toString();
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*עונה\s*\d+.*$'), '');
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*פרק(?:ים)?\s*[\d+ ].*$'), '');
    return s.trim();
  }

  int seasonOf(Map<String, dynamic> item) =>
      int.tryParse(
        RegExp(
              r'עונה\s*(\d+)',
            ).firstMatch(item['title'].toString())?.group(1) ??
            '',
      ) ??
      0;

  int episodeOf(Map<String, dynamic> item) =>
      int.tryParse(
        RegExp(r'פרק\s*(\d+)').firstMatch(item['title'].toString())?.group(1) ??
            '',
      ) ??
      0;

  final bySeries = <String, List<Map<String, dynamic>>>{};
  for (final item in items) {
    bySeries
        .putIfAbsent(seriesOf(item), () => <Map<String, dynamic>>[])
        .add(item);
  }
  final sorted = bySeries.entries.toList()
    ..sort((a, b) => b.value.length.compareTo(a.value.length));
  out.writeln('\n=== series (${sorted.length}) ===');
  for (final e in sorted) {
    if (e.value.length < 2) continue;
    out.writeln('[${e.value.length}] ${e.key}');
  }

  // Duplicate season+episode inside the same series.
  out.writeln('\n=== duplicate season/episode inside a series ===');
  var dupTotal = 0;
  for (final e in sorted) {
    final seen = <String, int>{};
    for (final item in e.value) {
      final ep = episodeOf(item);
      if (ep == 0) continue;
      final key = '${seasonOf(item)}-$ep';
      seen[key] = (seen[key] ?? 0) + 1;
    }
    final dups = seen.entries.where((x) => x.value > 1).toList();
    if (dups.isEmpty) continue;
    dupTotal += dups.length;
    out.writeln(
      '[${e.key}] ${dups.map((d) => '${d.key}x${d.value}').join(', ')}',
    );
  }
  out.writeln('total duplicate numbers: $dupTotal');

  // The same episode number appearing under two different series names.
  out.writeln(
    '\n=== overlapping series (same episode numbers, different names) ===',
  );
  final names = sorted.map((e) => e.key).toList();
  for (var i = 0; i < names.length; i++) {
    for (var j = i + 1; j < names.length; j++) {
      final a = names[i];
      final b = names[j];
      if (a.length < 2 || b.length < 2) continue;
      if (!a.contains(b) && !b.contains(a)) continue;
      final setA = <String>{
        for (final item in bySeries[a]!)
          if (episodeOf(item) > 0) '${seasonOf(item)}-${episodeOf(item)}',
      };
      final setB = <String>{
        for (final item in bySeries[b]!)
          if (episodeOf(item) > 0) '${seasonOf(item)}-${episodeOf(item)}',
      };
      final shared = setA.intersection(setB);
      if (shared.isEmpty) continue;
      out.writeln(
        '"$a" (${bySeries[a]!.length}) vs "$b" (${bySeries[b]!.length}) '
        'shared=${shared.length}',
      );
    }
  }

  // Leftover junk.
  out.writeln('\n=== titles with commas / pipes / brackets ===');
  for (final item in items) {
    final t = item['title'].toString();
    if (RegExp(r'[,|\[\]]').hasMatch(t)) out.writeln('  $t');
  }
  out.writeln(
    '\n=== titles with latin-only trailing noise or digits at the end ===',
  );
  for (final item in items) {
    final t = item['title'].toString();
    if (RegExp(r'[A-Za-z]{3,}').hasMatch(t) && RegExp(r'[א-ת]').hasMatch(t)) {
      out.writeln('  $t');
    }
  }

  out.writeln('\n=== suspicious descriptions ===');
  for (final item in items) {
    final d = item['description'].toString();
    if (d.isEmpty) continue;
    if (d.startsWith('מתוך') ||
        d.contains('http') ||
        d.contains('·') ||
        d.contains('/') ||
        RegExp(r'\bmp4\b', caseSensitive: false).hasMatch(d)) {
      out.writeln('  [${item['title']}] $d');
    }
  }
  out.writeln('\n=== empty descriptions ===');
  out.writeln(items.where((i) => i['description'].toString().isEmpty).length);

  File(
    '${Platform.environment['TEMP']}\\opencode\\audit_catalog.txt',
  ).writeAsStringSync(out.toString());
  stdout.writeln('audit written');
}
