import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'drive_link_service.dart';

/// A downloadable subtitle track listed in `content/subtitles.json`.
class SubtitleTrack {
  const SubtitleTrack({
    required this.language,
    required this.label,
    required this.url,
    this.kind = 'text',
    this.subtitleUrl = '',
  });

  final String language;
  final String label;
  final String url;

  /// For [isVideoSource] tracks: an optional SRT to overlay on that copy.
  final String subtitleUrl;

  /// `text` for a real subtitle file, or `video` for an alternate copy of the
  /// movie that already has (partial) subtitles burned in.
  final String kind;

  bool get isVideoSource => kind == 'video';
}

/// One timed subtitle line.
class SubtitleCue {
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;

  double get startSeconds => start.inMilliseconds / 1000;
  double get endSeconds => end.inMilliseconds / 1000;
}

/// Loads subtitle tracks for a title, downloads them and prepares them for
/// the WebView player.
///
/// The manifest is bundled in `content/subtitles.json`; the subtitle files
/// themselves are streamed from links (currently a public Drive folder), so
/// the app never ships subtitle text in the APK.
class SubtitleService {
  SubtitleService._();

  static const String _manifestAsset = 'content/subtitles.json';

  static Map<String, List<SubtitleTrack>>? _manifest;
  static final Map<String, List<SubtitleCue>> _cueCache =
      <String, List<SubtitleCue>>{};

  static Future<void> _ensureManifest() async {
    if (_manifest != null) return;

    final tracks = <String, List<SubtitleTrack>>{};
    try {
      final raw = await rootBundle.loadString(_manifestAsset);
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final items = decoded['items'];
        if (items is Map<String, dynamic>) {
          items.forEach((key, value) {
            if (value is! List) return;
            final list = value
                .whereType<Map<String, dynamic>>()
                .map(
                  (entry) => SubtitleTrack(
                    language: (entry['lang'] ?? '').toString(),
                    label: (entry['label'] ?? entry['lang'] ?? '').toString(),
                    url: (entry['url'] ?? '').toString(),
                    kind: (entry['kind'] ?? 'text').toString(),
                    subtitleUrl: (entry['subtitleUrl'] ?? '').toString(),
                  ),
                )
                .where((track) => track.url.isNotEmpty)
                .toList(growable: false);
            if (list.isNotEmpty) tracks[key] = list;
          });
        }
      }
    } catch (_) {
      // A missing or broken manifest simply means no subtitles are offered.
    }
    _manifest = tracks;
  }

  /// Tracks for the given Drive link, matched by catalog id first and then by
  /// the Drive file id so the same subtitle works for duplicate copies.
  static Future<List<SubtitleTrack>> tracksFor(
    String driveUrl, {
    String? videoId,
  }) async {
    await _ensureManifest();
    final manifest = _manifest!;

    if (videoId != null && videoId.isNotEmpty) {
      final byId = manifest[videoId];
      if (byId != null) return byId;
    }

    final parsed = DriveLinkService.parseDriveLink(driveUrl);
    if (parsed != null) {
      final byFile = manifest[parsed.fileId];
      if (byFile != null) return byFile;
    }

    return const <SubtitleTrack>[];
  }

  /// Downloads and parses [track], caching the cues for this session.
  static Future<List<SubtitleCue>> loadCues(
    SubtitleTrack track, {
    http.Client? client,
  }) async {
    final cached = _cueCache[track.url];
    if (cached != null) return cached;

    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(Uri.parse(track.url))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final text = decodeSubtitleBytes(response.bodyBytes);
      if (text.trimLeft().startsWith('<')) {
        throw const FormatException(
          'השרת החזיר דף HTML במקום קובץ כתוביות (ייתכן שהקישור דורש הרשאה)',
        );
      }

      final cues = parseSrt(text);
      if (cues.isEmpty) {
        throw const FormatException('קובץ הכתוביות ריק או לא בפורמט SRT');
      }

      _cueCache[track.url] = cues;
      return cues;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Decodes UTF-8 (with or without BOM), UTF-16 with BOM, and falls back to
  /// Windows-1255, the common encoding of Hebrew subtitle files.
  static String decodeSubtitleBytes(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final codes = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        codes.add(bytes[i] | (bytes[i + 1] << 8));
      }
      return String.fromCharCodes(codes);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final codes = <int>[];
      for (var i = 2; i + 1 < bytes.length; i += 2) {
        codes.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(codes);
    }

    try {
      return utf8.decode(bytes);
    } on FormatException {
      return _decodeWindows1255(bytes);
    }
  }

  static String _decodeWindows1255(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      if (byte < 0x80) {
        buffer.writeCharCode(byte);
      } else {
        buffer.writeCharCode(_cp1255High[byte - 0x80]);
      }
    }
    return buffer.toString();
  }

  /// Parses SubRip text into cues, tolerating missing indexes and CRLF.
  static List<SubtitleCue> parseSrt(String raw) {
    final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = text.split(RegExp(r'\n\s*\n'));
    final cues = <SubtitleCue>[];

    for (final block in blocks) {
      final lines = block
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList(growable: false);
      if (lines.isEmpty) continue;

      var timingIndex = 0;
      if (!lines[0].contains('-->') &&
          lines.length > 1 &&
          lines[1].contains('-->')) {
        timingIndex = 1;
      }
      if (timingIndex >= lines.length || !lines[timingIndex].contains('-->')) {
        continue;
      }

      final parts = lines[timingIndex].split('-->');
      if (parts.length != 2) continue;

      final start = _parseTimestamp(parts[0]);
      final end = _parseTimestamp(parts[1]);
      if (start == null || end == null || end <= start) continue;

      final textLines = lines
          .sublist(timingIndex + 1)
          .map(_cleanCueText)
          .where((line) => line.isNotEmpty)
          .toList(growable: false);
      if (textLines.isEmpty) continue;

      cues.add(SubtitleCue(start: start, end: end, text: textLines.join('\n')));
    }

    return cues;
  }

  static Duration? _parseTimestamp(String raw) {
    final match = RegExp(
      r'(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})',
    ).firstMatch(raw);
    if (match != null) {
      final ms = int.parse(match.group(4)!.padRight(3, '0'));
      return Duration(
        hours: int.parse(match.group(1)!),
        minutes: int.parse(match.group(2)!),
        seconds: int.parse(match.group(3)!),
        milliseconds: ms,
      );
    }

    final short = RegExp(r'(\d{1,2}):(\d{2})[,.](\d{1,3})').firstMatch(raw);
    if (short != null) {
      final ms = int.parse(short.group(3)!.padRight(3, '0'));
      return Duration(
        minutes: int.parse(short.group(1)!),
        seconds: int.parse(short.group(2)!),
        milliseconds: ms,
      );
    }

    return null;
  }

  /// Removes SRT styling tags and positioning codes while keeping the words.
  static String _cleanCueText(String line) {
    return line
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
        .trim();
  }

  /// Compact JSON consumed by the in-page overlay (`{s, e, t}`).
  static String cuesToJson(List<SubtitleCue> cues) {
    final encoded = jsonEncode(
      cues
          .map(
            (cue) => <String, Object>{
              's': cue.startSeconds,
              'e': cue.endSeconds,
              't': cue.text,
            },
          )
          .toList(growable: false),
    );
    // These are valid in JSON but break a JavaScript string literal.
    return encoded
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
  }

  /// Idempotent overlay engine injected into the WebView.
  ///
  /// It renders the active cue as an HTML overlay above the video, which works
  /// with any player (JWPlayer included) and keeps the styling under our
  /// control. Positive offsets delay the subtitles.
  static const String overlayScript = r'''
(function () {
  if (window.__ndSubs) return;
  var state = { cues: [], offset: 0, active: false, raf: 0, el: null, video: null };

  function esc(t) {
    return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  function ensure() {
    state.video = document.querySelector('video');
    if (!state.video) return false;
    if (!state.el || !state.el.isConnected) {
      var el = document.createElement('div');
      el.id = '__nd_subs';
      el.style.cssText = 'position:fixed;left:0;right:0;bottom:11%;z-index:2147483647;text-align:center;pointer-events:none;padding:0 5%;font-family:sans-serif;';
      document.body.appendChild(el);
      state.el = el;
    }
    return true;
  }

  function frame() {
    state.raf = 0;
    if (!state.active) {
      if (state.el) state.el.textContent = '';
      return;
    }
    if (!ensure()) {
      state.raf = requestAnimationFrame(frame);
      return;
    }
    var t = state.video.currentTime - state.offset;
    var text = '';
    for (var i = 0; i < state.cues.length; i++) {
      var c = state.cues[i];
      if (t >= c.s && t <= c.e) { text = c.t; break; }
    }
    if (text) {
      state.el.innerHTML = '<span dir="auto" style="display:inline-block;background:rgba(0,0,0,.72);color:#fff;font-size:17px;line-height:1.35;padding:2px 9px;border-radius:4px;white-space:pre-line;text-shadow:0 1px 2px #000">' + esc(text) + '</span>';
    } else {
      state.el.textContent = '';
    }
    state.raf = requestAnimationFrame(frame);
  }

  window.__ndSubs = {
    setCues: function (cues, offset, active) {
      state.cues = cues || [];
      state.offset = offset || 0;
      state.active = active !== false;
      if (!state.raf) state.raf = requestAnimationFrame(frame);
    },
    setOffset: function (offset) { state.offset = offset || 0; },
    setActive: function (active) {
      state.active = !!active;
      if (state.active && !state.raf) state.raf = requestAnimationFrame(frame);
      if (!state.active && state.el) state.el.textContent = '';
    },
    stop: function () {
      state.active = false;
      state.cues = [];
      if (state.el) state.el.textContent = '';
      if (state.raf) { cancelAnimationFrame(state.raf); state.raf = 0; }
    }
  };
})();
''';

  /// Windows-1255 code points for bytes 0x80-0xFF.
  static const List<int> _cp1255High = <int>[
    8364,
    129,
    8218,
    402,
    8222,
    8230,
    8224,
    8225,
    710,
    8240,
    138,
    8249,
    140,
    141,
    142,
    143,
    144,
    8216,
    8217,
    8220,
    8221,
    8226,
    8211,
    8212,
    732,
    8482,
    154,
    8250,
    156,
    157,
    158,
    159,
    160,
    161,
    162,
    163,
    8362,
    165,
    166,
    167,
    168,
    169,
    215,
    171,
    172,
    173,
    174,
    175,
    176,
    177,
    178,
    179,
    180,
    181,
    182,
    183,
    184,
    185,
    247,
    187,
    188,
    189,
    190,
    191,
    1456,
    1457,
    1458,
    1459,
    1460,
    1461,
    1462,
    1463,
    1464,
    1465,
    1466,
    1467,
    1468,
    1469,
    1470,
    1471,
    1472,
    1473,
    1474,
    1475,
    1520,
    1521,
    1522,
    1523,
    1524,
    0xFFFD,
    0xFFFD,
    0xFFFD,
    0xFFFD,
    0xFFFD,
    0xFFFD,
    0xFFFD,
    1488,
    1489,
    1490,
    1491,
    1492,
    1493,
    1494,
    1495,
    1496,
    1497,
    1498,
    1499,
    1500,
    1501,
    1502,
    1503,
    1504,
    1505,
    1506,
    1507,
    1508,
    1509,
    1510,
    1511,
    1512,
    1513,
    1514,
    0xFFFD,
    0xFFFD,
    8206,
    8207,
    0xFFFD,
  ];
}
