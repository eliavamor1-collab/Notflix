import 'dart:convert';
import 'dart:io';

/// The catalog is kept as two files: standalone films and series episodes.
const List<String> catalogPaths = <String>[
  'content/movies.json',
  'content/series.json',
];

/// A title with a season or episode marker belongs to the series file.
final RegExp _episodeMarker = RegExp(r'(פרק|עונה\s*\d+)');

/// Reads the whole catalog, films first. Pass [path] to read one file instead.
List<Map<String, dynamic>> readCatalog({String? path}) {
  final items = <Map<String, dynamic>>[];
  for (final file in path == null ? catalogPaths : <String>[path]) {
    if (!File(file).existsSync()) continue;
    items.addAll(
      (jsonDecode(File(file).readAsStringSync()) as List<dynamic>)
          .cast<Map<String, dynamic>>(),
    );
  }
  return items;
}

/// Writes the catalog back, splitting each entry into its own file.
void writeCatalog(List<Map<String, dynamic>> items) {
  final movies = <Map<String, dynamic>>[];
  final series = <Map<String, dynamic>>[];
  for (final item in items) {
    final title = (item['title'] ?? '').toString();
    (_episodeMarker.hasMatch(title) ? series : movies).add(item);
  }
  const encoder = JsonEncoder.withIndent('  ');
  File(catalogPaths[0]).writeAsStringSync(encoder.convert(movies));
  File(catalogPaths[1]).writeAsStringSync(encoder.convert(series));
}
