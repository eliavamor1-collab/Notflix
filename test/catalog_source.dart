import 'dart:convert';
import 'dart:io';

/// The catalog as the app sees it: standalone films first, then episodes.
List<Map<String, dynamic>> readCatalog() {
  final items = <Map<String, dynamic>>[];
  for (final path in <String>['content/movies.json', 'content/series.json']) {
    final file = File(path);
    if (!file.existsSync()) continue;
    items.addAll(
      (jsonDecode(file.readAsStringSync()) as List<dynamic>)
          .cast<Map<String, dynamic>>(),
    );
  }
  return items;
}
