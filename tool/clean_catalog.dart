// Catalog cleanup tool: normalizes titles, merges duplicate categories,
// removes duplicate episodes, and replaces junk descriptions.
//
// Run with: dart run tool/clean_catalog.dart [--apply] [--fetch]
//
//   --apply  writes content/videos.json (default is a dry run + report)
//   --fetch  refreshes the Wikipedia synopsis cache (network)
import 'dart:convert';
import 'dart:io';

const List<String> _tailJunk = <String>[
  r'''הועלה.*$''',
  r'''הועלתה.*$''',
  r'''ע["״'’]י\s.*$''',
  r'''בלעדי.*$''',
  r'''בשידורי בכורה.*$''',
  r'''בכורה ביוטיוב.*$''',
  r'''מיוחד ל.*$''',
  r'''רשת קבוצות.*$''',
  r'''העולה ראובן.*$''',
  r'''צוות אריאל.*$''',
  r'''יעל ויוחאי.*$''',
  r'''יוחאי יעל.*$''',
  r'''יוחאי של.*$''',
  r'''סתם מישהו.*$''',
  r'''נתנאל של.*$''',
  r'''חננאל.*$''',
  r'''Gavishahar.*$''',
  r'''עותק נוסף$''',
  r'''עותק של\s*''',
];

const List<String> _qualityJunk = <String>[
  'HD',
  'FHD',
  'UHD',
  'High',
  'BluRay',
  'BDRip',
  'DVDRip',
  'WEBRip',
  'WEB-DL',
  'WEB DL',
  'x264',
  'x265',
  'HEVC',
  'AAC',
  '1080p',
  '720p',
  '480p',
  '360p',
  '4K',
  'ת מ',
  'ת.מ',
];

/// Show names that differ only by a stray prefix/suffix or a typo.
const Map<String, String> _seriesAliases = <String, String>{
  'שנות ה80': 'שנות השמונים',
  'שנות ה-80': 'שנות השמונים',
  'החץ הירוק': 'החץ',
  "פלמ\"ח - פלמח": 'פלמ"ח',
  'מורשות - Legacies': 'מורשות',
  'אווטאר שבעת המקלטים': 'אווטאר: שבעת המקלטים',
  'אווטאר: שבעת המוקלטים': 'אווטאר: שבעת המקלטים',
  'השמועה - Hearsay': 'השמועה',
  'הזמר במסכה': 'הזמר במסיכה',
  'גרוויטי': 'גרוויטי פלוס',
  'פשוטע': 'הפשוטע',
  'משה סדרות - ברוקלין 99': 'ברוקלין 99',
  'משה סדרות - מורשות': 'מורשות',
  'חננאל סרטים המאה': 'המאה',
  "לגו נינג'גו - נינג'גו": "לגו נינג'גו",
  'True גאליס': 'גאליס',
};

/// Catalog-builder leftovers that are not real titles.
const Set<String> _dropIds = <String>{'154', '303'};

/// Names whose bare article is a different subject (a book, another show).
/// The synopsis is read from the article given here instead.
const Map<String, String> _synopsisOverrides = <String, String>{
  'משחקי הכס': 'משחקי הכס (סדרת טלוויזיה)',
  'יומנו של חנון': 'יומנו של חנון (סרט)',
  'קזבלן': 'קזבלן (סרט)',
  "פרסי ג'קסון": "פרסי ג'קסון וגנב הברק (סרט)",
  'שומרי הגלקסיה': 'שומרי הגלקסיה (סרט)',
  'משחקי הרעב': 'משחקי הרעב (סרט)',
  '13 סיבות למה': '13 סיבות (סדרת טלוויזיה)',
};

/// Names with no matching article: a wrong synopsis is worse than none.
const Set<String> _synopsisDrops = <String>{'היורשים', "ג'ומנג'י"};

/// The bare name of a movie, without a year or a dub/subtitle tag.
String _baseName(String title) {
  var t = title.replaceAll(RegExp(r'\s*\(\d{4}\)\s*$'), '');
  t = t.replaceAll(
    RegExp(
      r'\s*[-–]\s*(?:מדובב|מתורגם|עם כתוביות|בלי כתוביות|ללא כתוביות)\s*$',
    ),
    '',
  );
  return _squash(t);
}

const Map<String, String> _categoryAliases = <String, String>{
  "חברים | Friends - עונה 1": 'חברים',
  'חברים (Friends)': 'חברים',
  'נעלמים - עונה 2': 'נעלמים',
  'בת השוטר - עונה 2': 'בת השוטר',
  'הישרדות - עונה 8': 'הישרדות',
  'אווטאר: שבעת המוקלטים': 'אווטאר: שבעת המקלטים',
  'אווטאר (סרטים)': 'אווטאר',
  'בני אור (2000)': 'בני אור',
  'עידן הקרח - כל הסרטים': 'עידן הקרח',
  'סרטי מפלצת של מלון': 'מפלצת של מלון',
  'שנות ה80': 'שנות השמונים',
  'הקלמרים - hakalmarim': 'הקלמרים',
  'בנות גילמור - gilmore-girls': 'בנות גילמור',
  'ברוקלין 99 - brooklyn-nine-nine': 'ברוקלין 99',
  'אנימציה': 'סרטים נוספים',
  'מדע בדיוני': 'סרטים נוספים',
  // A Drive folder name, not a shelf anyone can read.
  "א'-ב'": 'מבחר',
  'אל תשתעשעי, נאגאטורו': 'אל תשתעשעי איתי',
  'גרוויטי פלוס': 'גרוויטי פולס',
  'גרוויטי פלוס פלוס': 'גרוויטי פולס',
};

final RegExp _invisible = RegExp(
  r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\u061C\uFEFF]',
);

String _squash(String value) =>
    value.replaceAll(_invisible, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Normalizes one title to `name - עונה N פרק M` when it is an episode.
String normalizeTitle(String raw) {
  var t = _squash(raw);

  // File names that leaked into the title.
  t = t.replaceAll(
    RegExp(
      r'\.(mp4|mkv|avi|mov|webm|m4v|wmv|flv|mpg|mpeg|ts)\b',
      caseSensitive: false,
    ),
    ' ',
  );
  t = t.replaceAll(RegExp(r'\b(mkv|mp4|avi|mov)\b', caseSensitive: false), ' ');
  t = t.replaceAll(RegExp(r'https?://\S+'), ' ');
  t = t.replaceAll(
    RegExp(r'photos\s+google\s+com\S*', caseSensitive: false),
    ' ',
  );

  // Credits, uploader names and channel notes that trail the real title.
  for (final pattern in _tailJunk) {
    final match = RegExp(pattern).firstMatch(t);
    if (match != null && match.start > 0) {
      t = t.substring(0, match.start);
    }
  }

  for (final junk in _qualityJunk) {
    t = t.replaceAll(
      RegExp(
        r'(?<![\wא-ת])' + RegExp.escape(junk) + r'(?![\wא-ת])',
        caseSensitive: false,
      ),
      ' ',
    );
  }

  // `מורשות - 15 mkv עונה 3` — episode before the season marker.
  final swapped = RegExp(
    r'^(.+?)\s*[-–]\s*(\d+)\s*עונה\s*(\d+)\s*$',
  ).firstMatch(t);
  if (swapped != null) {
    t = '${swapped.group(1)} - עונה ${swapped.group(3)} פרק ${swapped.group(2)}';
  }

  // Commas and pipes between "עונה 1" and "פרק 2".
  t = t.replaceAll(RegExp(r'[,;]\s*(?=(פרק|עונה))'), ' ');
  t = t.replaceAll(RegExp(r'\s*[|•·]+\s*'), ' ');
  t = t.replaceAll(RegExp(r'\s*[-–—]\s*[-–—]\s*'), ' - ');

  // S01E02 / S1 EP2 / season 1 episode 2.
  t = t.replaceAllMapped(
    RegExp(
      r'\bS\s*(\d{1,2})\s*[-_. ]?\s*E\s*P?\s*(\d{1,3})\b',
      caseSensitive: false,
    ),
    (m) => 'עונה ${m[1]} פרק ${m[2]}',
  );
  t = t.replaceAllMapped(
    RegExp(r'season\s*(\d{1,2})\s*episode\s*(\d{1,3})', caseSensitive: false),
    (m) => 'עונה ${m[1]} פרק ${m[2]}',
  );

  // Compact Hebrew: ע1פ5 / עונה 2 פ 7.
  t = t.replaceAllMapped(
    RegExp(r'ע(?:ונה)?\s*(\d{1,2})\s*פ\s*(\d{1,3})'),
    (m) => 'עונה ${m[1]} פרק ${m[2]}',
  );

  // `עונה 3 - 14`, `עונה 3 - פרק 14`, `עונה 3, פרק 14`, `עונה 3 פרק 14`.
  t = t.replaceAllMapped(
    RegExp(
      r'עונה\s*(\d{1,2})\s*(?:[-–—,|:.]\s*)?(?:פרק\s*)?(\d{1,3}(?:\s*\+\s*\d{1,3})*)',
    ),
    (m) => 'עונה ${m[1]} פרק ${m[2]!.replaceAll(RegExp(r'\s+'), '')}',
  );

  // `פ4` inside a season context.
  if (RegExp(r'עונה\s*\d+').hasMatch(t)) {
    t = t.replaceAllMapped(
      RegExp(r'(?<![\wא-ת])פ\s*(\d{1,3})(?![\wא-ת])'),
      (m) => 'פרק ${m[1]}',
    );
  }

  // Version tags that used a comma: "גנוב על הירח, מדובב".
  t = t.replaceAll(
    RegExp(r',\s*(?=(?:מדובב|מתורגם|עם כתוביות|בלי כתוביות|ללא כתוביות))'),
    ' - ',
  );
  t = t.replaceAll(RegExp(r'\s*,\s*עם כתוביות.*$'), ' - עם כתוביות');
  // Builder notes such as "(שם הקובץ מסתיים ב-jpg, ייתכן שזו תמונה בלבד)".
  t = t.replaceAll(RegExp(r'\s*\(שם הקובץ[^)]*\)'), ' ');
  t = t.replaceAll(RegExp(r'\s*\(לא צוינה עונה\)'), ' ');
  // A botched substitution left a literal "$1" in a few titles.
  t = t.replaceAll(RegExp(r'\s*\$\d+'), ' ');
  t = t.replaceAll(RegExp(r'\s*:\s*-\s*\d+\s*$'), ' ');
  t = t.replaceAll(RegExp(r'\s*:\s*$'), ' ');

  // Copy markers such as "(2)".
  t = t.replaceAll(RegExp(r'\s*\(\s*\d\s*\)\s*$'), ' ');
  t = t.replaceAll(RegExp(r'\s*עותק נוסף\s*$'), ' ');

  t = _squash(t);
  t = t.replaceAll(RegExp(r'\s*[-–—]\s*$'), '');
  t = t.replaceAll(RegExp(r'^\s*[-–—:]\s*'), '');

  // `עונה 1 פרק 1 אילת` — the show name ended up after the episode.
  final trailing = RegExp(
    r'^(עונה\s*\d+\s*פרק\s*[\d+ ]+)\s+(.+)$',
  ).firstMatch(t);
  if (trailing != null) {
    final rest = trailing.group(2)!.trim();
    if (rest.length > 1 && !RegExp(r'^[\d\s+]+$').hasMatch(rest)) {
      t = '$rest - ${trailing.group(1)!.trim()}';
    }
  }

  // "השמועה - Hearsay עונה 1 פרק 3" / "בנות גילמור - gilmore-girls עונה 1":
  // a Latin alias sitting between the Hebrew name and the episode marker.
  t = t.replaceAllMapped(
    RegExp(r"\s+-\s+[A-Za-z][A-Za-z0-9 .'-]*?\s+(?=עונה\s*\d)"),
    (m) => ' ',
  );

  // Release tags and Latin episode names after the episode number.
  t = t.replaceAllMapped(RegExp(r'^(.*?עונה\s*\d+\s*פרק\s*[\d+ ]+)\s+(.+)$'), (
    m,
  ) {
    final tail = m[2]!.trim();
    if (RegExp(r'[א-ת]').hasMatch(tail)) return m[0]!;
    return m[1]!;
  });

  // Insert the separator Notflix-style: "חברים - עונה 1 פרק 1".
  final episode = RegExp(r'עונה\s*\d+\s*פרק\s*[\d+ ]+$').firstMatch(t);
  if (episode != null && episode.start > 0) {
    final head = t
        .substring(0, episode.start)
        .replaceAll(RegExp(r'[\s\-–—:]+$'), '');
    final tail = t.substring(episode.start).trim();
    t = head.isEmpty ? tail : '$head - $tail';
  }

  // A title repeated twice ("חברים - חברים - עונה 1").
  final parts = t.split(RegExp(r'\s+-\s+'));
  if (parts.length > 1) {
    final kept = <String>[];
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i].trim();
      if (p.isEmpty) continue;
      // Drop Latin-only segments such as "gilmore-girls", but never the name.
      if (i > 0 && !RegExp(r'[א-ת]').hasMatch(p)) continue;
      final duplicate = kept.any(
        (q) => q == p || q.startsWith('$p ') || p.startsWith('$q '),
      );
      if (!duplicate) kept.add(p);
    }
    if (kept.isNotEmpty) t = kept.join(' - ');
  }

  // All-caps Latin tags such as "הג׳וקר JOKER (2019)".
  if (RegExp(r'[א-ת]').hasMatch(t)) {
    t = t.replaceAll(
      RegExp(r'\s*\b[A-Z][A-Z0-9]{2,}(?:\s+[A-Z0-9]{2,})*\b'),
      ' ',
    );
  }

  t = _squash(t).replaceAll(RegExp(r'[\s\-–—:;,|]+$'), '');

  // Trailing fragments left over from the file name.
  t = t.replaceAll(RegExp(r'(פרק\s*[\d+\- ]+)\s*(?:של|ו|ס|ב|ל)\s*$'), r'$1');
  t = t.replaceAll(RegExp(r'\s+\d{1,2}\s+\d{1,2}\s+\d{2,4}\s*$'), ' ');
  t = t.replaceAll(RegExp(r'[\s\-–—:;,|]+$'), '');

  return _applySeriesAlias(_squash(t));
}

/// Rewrites the show-name prefix when it is a known variant of another show.
String _applySeriesAlias(String title) {
  final keys = _seriesAliases.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final key in keys) {
    if (title == key) return _seriesAliases[key]!;
    if (!title.startsWith(key)) continue;
    final rest = title.substring(key.length);
    if (rest.startsWith(' - ') ||
        rest.startsWith(' עונה') ||
        rest.startsWith(' פרק')) {
      return '${_seriesAliases[key]}$rest';
    }
  }
  return title;
}

/// Removes a leading "title. " / "series - episode. " label from a synopsis.
String? stripDescriptionPrefix(String text, String title, String seriesName) {
  final dot = RegExp('[.\\u05C3]\\s').firstMatch(text);
  if (dot == null || dot.start > 100) return null;
  final head = text.substring(0, dot.start).trim();
  final looksLikeLabel =
      head.contains('פרק') ||
      head.contains('עונה') ||
      (seriesName.length > 1 && head.startsWith(seriesName)) ||
      (title.length > 1 && head.startsWith(title));
  if (!looksLikeLabel) return null;
  return text.substring(dot.end).trim();
}

String normalizeCategory(String raw) {
  var c = _squash(raw);
  if (_categoryAliases.containsKey(c)) c = _categoryAliases[c]!;
  if (_seriesAliases.containsKey(c)) c = _seriesAliases[c]!;
  c = c.replaceAll(RegExp(r'\s*[-–]\s*עונה\s*\d+\s*$'), '');
  c = c.replaceAll(RegExp(r'\s*[-–]\s*כל הסרטים\s*$'), '');
  c = c.replaceAll(RegExp(r'\s*\((?:\d{4}|סרטים)\)\s*$'), '');
  c = c.replaceAll(RegExp(r'\s*[-–]\s*[a-z0-9-]+$'), '');
  return _squash(c);
}

class _Entry {
  _Entry(this.json, this.index);
  final Map<String, dynamic> json;
  final int index;

  String get id => (json['id'] ?? '').toString();
  String get title => (json['title'] ?? '').toString();
  String get category => (json['category'] ?? '').toString();
  String get description => (json['description'] ?? '').toString();
  int? get year => json['year'] is int ? json['year'] as int : null;
  bool get hasArt => ((json['thumbnailUrl'] ?? '') as String).isNotEmpty;

  int get season =>
      int.tryParse(RegExp(r'עונה\s*(\d+)').firstMatch(title)?.group(1) ?? '') ??
      0;
  int get episode =>
      int.tryParse(RegExp(r'פרק\s*(\d+)').firstMatch(title)?.group(1) ?? '') ??
      0;
  String get seriesName {
    var s = title;
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*עונה\s*\d+.*$'), '');
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*פרק(?:ים)?\s*[\d+ ].*$'), '');
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*ע\s*\d+\s*פ\s*\d+.*$'), '');
    s = s.replaceAll(RegExp(r'\s*[-–]?\s*חלק\s*[\d+ ].*$'), '');
    return s.trim().replaceAll(RegExp(r'[\s\-–]+$'), '');
  }
}

void main(List<String> args) async {
  final apply = args.contains('--apply');
  final fetch = args.contains('--fetch');
  final catalogFile = File('content/videos.json');
  final report = StringBuffer();

  final decoded = jsonDecode(catalogFile.readAsStringSync()) as List<dynamic>;
  final entries = <_Entry>[
    for (var i = 0; i < decoded.length; i++)
      if (!_dropIds.contains(
        (decoded[i] as Map<String, dynamic>)['id'].toString(),
      ))
        _Entry(Map<String, dynamic>.from(decoded[i] as Map), i),
  ];
  report.writeln('start: ${entries.length} entries');

  // 1. Normalize titles and categories.
  var titlesChanged = 0;
  var categoriesChanged = 0;
  for (final e in entries) {
    final oldTitle = e.title;
    final oldCategory = e.category;
    final title = normalizeTitle(oldTitle);
    final category = normalizeCategory(oldCategory);
    if (title != oldTitle) titlesChanged++;
    if (category != oldCategory) categoriesChanged++;
    if (title.isEmpty) continue;
    e.json['title'] = title;
    e.json['category'] = category.isEmpty ? oldCategory : category;
  }
  report.writeln('titles normalized: $titlesChanged');
  report.writeln('categories normalized: $categoriesChanged');

  // 1b. Episodes that sat in a mixed bucket belong on their show's shelf, so
  // the same show cannot appear twice with different episode sets.
  const genericShelves = <String>{'מבחר', 'סרטים נוספים'};
  final knownShelves = <String>{
    for (final e in entries)
      if (!genericShelves.contains(e.category)) e.category,
  };
  var rehomed = 0;
  for (final e in entries) {
    if (!genericShelves.contains(e.category)) continue;
    final show = e.seriesName != e.title ? e.seriesName : _baseName(e.title);
    if (show.length < 2 || !knownShelves.contains(show)) continue;
    if (show == e.category) continue;
    e.json['category'] = show;
    rehomed++;
  }
  report.writeln('re-homed into a real shelf: $rehomed');

  // 2. Drop exact duplicates (same title + category), keeping the best copy.
  final byTitle = <String, List<_Entry>>{};
  for (final e in entries) {
    byTitle.putIfAbsent('${e.category}|||${e.title}', () => <_Entry>[]).add(e);
  }
  final removed = <_Entry>[];
  final kept = <_Entry>[];
  for (final e in entries) {
    final group = byTitle['${e.category}|||${e.title}']!;
    if (group.length == 1) {
      kept.add(e);
      continue;
    }
    final best = _pickBest(group);
    if (identical(best, e)) {
      kept.add(e);
    } else {
      removed.add(e);
    }
  }
  report.writeln('removed exact duplicates: ${removed.length}');

  // 3. Drop duplicate episodes inside a series.
  final episodeGroups = <String, Map<String, List<_Entry>>>{};
  for (final e in kept) {
    if (e.episode == 0) continue;
    final key = '${e.seriesName}|||${e.season}';
    episodeGroups.putIfAbsent(key, () => <String, List<_Entry>>{});
    episodeGroups[key]!.putIfAbsent('${e.episode}', () => <_Entry>[]).add(e);
  }
  final droppedDupEpisodes = <_Entry>[];
  for (final seasons in episodeGroups.values) {
    for (final group in seasons.values) {
      if (group.length < 2) continue;
      final best = _pickBest(group);
      for (final e in group) {
        if (!identical(e, best)) droppedDupEpisodes.add(e);
      }
    }
  }
  kept.removeWhere(droppedDupEpisodes.contains);
  report.writeln('removed duplicate episodes: ${droppedDupEpisodes.length}');

  // 4. Named episodes (no number) that duplicate a fully numbered season.
  final numberedSeasons = <String, int>{};
  final namedSeasons = <String, List<_Entry>>{};
  for (final e in kept) {
    final key = '${e.seriesName}|||${e.season}';
    if (e.episode != 0) {
      numberedSeasons[key] = (numberedSeasons[key] ?? 0) + 1;
    } else if (e.season > 0) {
      namedSeasons.putIfAbsent(key, () => <_Entry>[]).add(e);
    }
  }
  final droppedNamed = <_Entry>[];
  namedSeasons.forEach((key, named) {
    final count = numberedSeasons[key] ?? 0;
    if (count < 5) return;
    // Only treat the named list as a duplicate copy when it is nearly as big
    // as the numbered one; a lone "ספיישל" is a real extra episode.
    if (named.length < count ~/ 2 || named.length < 3) return;
    droppedNamed.addAll(named);
  });
  kept.removeWhere(droppedNamed.contains);
  report.writeln(
    'removed named episodes shadowed by numbered ones: ${droppedNamed.length}',
  );

  // 5. Descriptions.
  var descCleaned = 0;
  for (final e in kept) {
    final d = _squash(e.description);
    if (d.isEmpty) {
      continue;
    }
    if (d.startsWith('מתוך ')) {
      e.json['description'] = '';
      descCleaned++;
      continue;
    }
    final stripped = stripDescriptionPrefix(d, e.title, e.seriesName);
    if (stripped != null) {
      e.json['description'] = stripped.length > 30 ? stripped : '';
      descCleaned++;
      continue;
    }
    // A "description" that is just the title again ("קופה ראשית") is noise.
    final bare = d.replaceAll(RegExp(r'\s*[-–]?\s*(?:עונה|פרק).*$'), '').trim();
    if (d.length < 25 || d == e.title || d == e.seriesName || d == bare) {
      e.json['description'] = '';
      descCleaned++;
    }
  }
  report.writeln('descriptions cleaned: $descCleaned');

  // 6. Series synopses for the titles whose description was junk.
  final synopses = await _loadSynopses(kept, fetch: fetch);
  var filled = 0;
  for (final e in kept) {
    if ((e.json['description'] ?? '').toString().isNotEmpty) continue;
    final synopsis = synopses[e.seriesName];
    if (synopsis != null && synopsis.isNotEmpty) {
      e.json['description'] = synopsis;
      filled++;
    }
  }
  report.writeln('synopses applied: $filled');

  // 7. Write.
  final out = <Map<String, dynamic>>[];
  for (final e in kept) {
    final json = <String, dynamic>{
      'id': e.json['id'],
      'title': e.json['title'],
      'driveLink': e.json['driveLink'],
      if ((e.json['thumbnailUrl'] ?? '').toString().isNotEmpty)
        'thumbnailUrl': e.json['thumbnailUrl'],
      if ((e.json['backdropUrl'] ?? '').toString().isNotEmpty)
        'backdropUrl': e.json['backdropUrl'],
      'description': e.json['description'] ?? '',
      'duration': e.json['duration'] ?? '',
      'category': e.json['category'],
      if (e.year != null) 'year': e.year,
      if (e.json['featured'] == true) 'featured': true,
    };
    out.add(json);
  }

  final buffer = StringBuffer('[\n');
  for (var i = 0; i < out.length; i++) {
    buffer.writeln('  {');
    final keys = out[i].keys.toList();
    for (var k = 0; k < keys.length; k++) {
      final key = keys[k];
      final value = out[i][key];
      final encoded = jsonEncode(value);
      buffer.writeln(
        '    ${jsonEncode(key)}: $encoded${k == keys.length - 1 ? '' : ','}',
      );
    }
    buffer.write('  }${i == out.length - 1 ? '' : ','}\n');
  }
  buffer.write(']\n');

  report.writeln('end: ${out.length} entries');

  final reportFile = File(
    '${Platform.environment['TEMP'] ?? '.'}\\opencode\\clean_catalog_report.txt',
  );
  reportFile.writeAsStringSync(report.toString());

  if (apply) {
    catalogFile.writeAsStringSync(buffer.toString());
    stdout.writeln('written ${out.length} entries');
  } else {
    File(
      '${Platform.environment['TEMP'] ?? '.'}\\opencode\\videos_candidate.json',
    ).writeAsStringSync(buffer.toString());
    stdout.writeln('dry run: ${out.length} entries');
  }
  stdout.write(report);
}

_Entry _pickBest(List<_Entry> group) {
  if (group.length == 1) return group.first;
  final sorted = List<_Entry>.from(group);
  sorted.sort((a, b) {
    // Prefer a clean canonical title, then artwork, then a real description.
    final scoreA = _score(a);
    final scoreB = _score(b);
    if (scoreA != scoreB) return scoreB.compareTo(scoreA);
    return a.title.length.compareTo(b.title.length);
  });
  return sorted.first;
}

int _score(_Entry e) {
  var score = 0;
  if (e.hasArt) score += 4;
  if (e.description.isNotEmpty && !e.description.startsWith('מתוך ')) {
    score += 2;
  }
  if (RegExp(r'עונה\s*\d+\s*פרק\s*\d+$').hasMatch(e.title)) score += 3;
  score += (20 - e.title.length.clamp(0, 20)) ~/ 4;
  // A copy filed on its own show's shelf beats one in a mixed bucket.
  if (e.category == e.seriesName) score += 2;
  if (e.category == 'מבחר' || e.category == 'סרטים נוספים') score -= 1;
  return score;
}

Map<String, String> _loadSynopsesSync() {
  final cacheFile = File('tool/synopsis_cache.json');
  final cache = <String, String>{};
  if (cacheFile.existsSync()) {
    final decoded = jsonDecode(cacheFile.readAsStringSync());
    if (decoded is Map<String, dynamic>) {
      decoded.forEach((k, v) => cache[k] = v.toString());
    }
  }
  return cache;
}

Future<Map<String, String>> _loadSynopses(
  List<_Entry> entries, {
  required bool fetch,
}) async {
  final cache = _loadSynopsesSync();
  if (!fetch) return cache;

  final names = <String>{};
  for (final e in entries) {
    final name = e.seriesName;
    if (name.length < 2) continue;
    names.add(name);
  }
  for (final name in _synopsisDrops) {
    cache.remove(name);
  }
  // Overridden names are always re-read so a wrong article never sticks.
  final pending = names
      .where((n) => !_synopsisDrops.contains(n))
      .where(
        (n) => (cache[n] ?? '').isEmpty || _synopsisOverrides.containsKey(n),
      )
      .toList();
  stdout.writeln('fetching ${pending.length} of ${names.length} synopses...');

  // Each name is looked up under a few likely article titles. Asking for 20
  // titles per request keeps the whole run at a handful of calls, which is
  // what the Wikimedia rate limit actually allows.
  final wanted = <String, List<String>>{};
  final titles = <String>[];
  for (final name in pending) {
    final override = _synopsisOverrides[name];
    final candidates = override != null
        ? <String>[override]
        : <String>[name, '$name (סדרת טלוויזיה)', '$name (סרט)'];
    wanted[name] = candidates;
    for (final c in candidates) {
      if (!titles.contains(c)) titles.add(c);
    }
  }

  final client = HttpClient();
  final extracts = <String, String>{};
  const chunk = 20;
  var hits = 0;
  for (var i = 0; i < titles.length; i += chunk) {
    final batch = titles.sublist(i, (i + chunk).clamp(0, titles.length));
    extracts.addAll(await _fetchExtracts(client, batch));
    for (final name in pending) {
      if ((cache[name] ?? '').isNotEmpty &&
          !_synopsisOverrides.containsKey(name)) {
        continue;
      }
      final synopsis = _pickSynopsis(name, wanted[name]!, extracts);
      if (synopsis == null) continue;
      cache[name] = synopsis;
      hits++;
    }
    _saveSynopses(cache);
    stdout.writeln(
      '  ${(i + batch.length).clamp(0, titles.length)}'
      '/${titles.length} titles ($hits hits)',
    );
  }
  client.close();
  _saveSynopses(cache);
  stdout.writeln('synopsis hits: $hits of ${pending.length}');
  return cache;
}

/// One title's extract, keyed by the article title Wikipedia resolved it to.
String? _pickSynopsis(
  String name,
  List<String> candidates,
  Map<String, String> extracts,
) {
  final base = name.replaceAll(RegExp(r'\s*\(.*$'), '').trim();
  final override = _synopsisOverrides[name];
  final found = <(String, String)>[];
  for (final candidate in candidates) {
    final extract = extracts[candidate];
    if (extract == null || extract.isEmpty) continue;
    // The article must be about this show, not a different one that shares a
    // prefix ("חברים בחווה" for "חברים"). An explicit override is trusted.
    if (candidate != override &&
        !candidate.startsWith(base) &&
        !extract.contains(base)) {
      continue;
    }
    found.add((candidate, extract));
  }
  if (found.isEmpty) return null;
  found.sort((a, b) {
    final aTv = a.$2.contains('סדרת טלוויזיה') ? 0 : 1;
    final bTv = b.$2.contains('סדרת טלוויזיה') ? 0 : 1;
    return aTv.compareTo(bTv);
  });
  return _shorten(found.first.$2);
}

void _saveSynopses(Map<String, String> cache) {
  File(
    'tool/synopsis_cache.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(cache));
}

/// Requests the intro extract of up to 20 article titles in one API call.
Future<Map<String, String>> _fetchExtracts(
  HttpClient client,
  List<String> titles,
) async {
  for (var attempt = 0; attempt < 5; attempt++) {
    try {
      final uri = Uri.https('he.wikipedia.org', '/w/api.php', <String, String>{
        'action': 'query',
        'titles': titles.join('|'),
        'prop': 'extracts',
        'exintro': '1',
        'explaintext': '1',
        'exlimit': 'max',
        'redirects': '1',
        'format': 'json',
      });
      final request = await client.getUrl(uri);
      request.headers.set(
        'User-Agent',
        'NotflixDriveCatalogTool/1.0 (personal catalog cleanup)',
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode == 429) {
        await Future<void>.delayed(Duration(seconds: 10 + attempt * 10));
        continue;
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final query = decoded['query'];
      final pages = query?['pages'];
      if (pages is! Map) return const <String, String>{};
      // A redirect answers under its target title; keep the requested name too.
      final redirectTo = <String, String>{};
      final redirects = query?['redirects'];
      if (redirects is List) {
        for (final entry in redirects) {
          final map = entry as Map<String, dynamic>;
          redirectTo[(map['from'] ?? '').toString()] = (map['to'] ?? '')
              .toString();
        }
      }
      final normalized = <String, String>{};
      final normalizedList = query?['normalized'];
      if (normalizedList is List) {
        for (final entry in normalizedList) {
          final map = entry as Map<String, dynamic>;
          normalized[(map['from'] ?? '').toString()] = (map['to'] ?? '')
              .toString();
        }
      }
      final out = <String, String>{};
      for (final page in pages.values) {
        final map = page as Map<String, dynamic>;
        final title = (map['title'] ?? '').toString();
        final extract = _squash((map['extract'] ?? '').toString());
        if (title.isEmpty || extract.length < 60) continue;
        if (extract.startsWith('האם התכוונתם') ||
            extract.contains('עשויים להתכוון')) {
          continue;
        }
        final head = extract.substring(
          0,
          extract.length < 200 ? extract.length : 200,
        );
        if (!RegExp(r'סדרה|סדרת|סרט|תוכנית').hasMatch(head)) continue;
        out[title] = extract;
      }
      // Let a caller look the result up by the title it asked for.
      for (final entry in redirectTo.entries) {
        final extract = out[entry.value];
        if (extract != null) out[entry.key] = extract;
      }
      for (final entry in normalized.entries) {
        final target = redirectTo[entry.value] ?? entry.value;
        final extract = out[target];
        if (extract != null) out[entry.key] = extract;
      }
      return out;
    } catch (_) {
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
  return const <String, String>{};
}

String _shorten(String text) {
  if (text.length <= 320) return text;
  var cut = text.lastIndexOf('.', 320);
  if (cut < 120) cut = 320;
  return text.substring(0, cut + 1).trim();
}
