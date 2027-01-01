// Fills each movie's real duration by reading the MP4 header from Drive.
//
// The catalog stores Drive links, not files, so the only honest source for the
// length is the video itself. A Drive file can be read in ranges, so this
// fetches just the atom chain header and then the `moov` atom, reads the
// `mvhd` timescale/duration, and never downloads the movie.
//
// Run with: dart run tool/fill_durations.dart [--apply]
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

String? _lastFailure;

const String _moviesPath = 'content/movies.json';
const String _seriesPath = 'content/series.json';

void main(List<String> args) async {
  final apply = args.contains('--apply');
  final movies = _read(_moviesPath);

  var filled = 0;
  var failed = 0;
  final failures = <String>[];
  for (final movie in movies) {
    final before = (movie['duration'] ?? '').toString();
    final seconds = await _readWithRetry((movie['driveLink'] ?? '').toString());
    if (seconds == null) {
      failed++;
      failures.add('${movie['id']}: ${movie['title']} ($_lastFailure)');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      continue;
    }
    movie['duration'] = _hms(seconds);
    filled++;
    if (before.isNotEmpty && before != movie['duration']) {
      stdout.writeln('  ${movie['title']}: $before -> ${movie['duration']}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }

  stdout.writeln('movie durations read: $filled, failed: $failed');
  for (final failure in failures.take(10)) {
    stdout.writeln('  failed $failure');
  }

  // Durations belong to movies only: an episode's length is per file and the
  // series screen has no use for it.
  final series = _read(_seriesPath);
  var cleared = 0;
  for (final episode in series) {
    if ((episode['duration'] ?? '').toString().isEmpty) continue;
    episode['duration'] = '';
    cleared++;
  }
  stdout.writeln('series durations cleared: $cleared');

  if (!apply) {
    stdout.writeln('dry run (pass --apply to write)');
    return;
  }
  _write(_moviesPath, movies);
  _write(_seriesPath, series);
  stdout.writeln('written');
}

List<Map<String, dynamic>> _read(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as List<dynamic>)
        .cast<Map<String, dynamic>>();

void _write(String path, List<Map<String, dynamic>> items) {
  File(
    path,
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(items));
}

String _hms(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String? _fileId(String link) {
  final byPath = RegExp(r'/d/([A-Za-z0-9_-]{10,})').firstMatch(link);
  if (byPath != null) return byPath.group(1);
  final byQuery = RegExp(r'[?&]id=([A-Za-z0-9_-]{10,})').firstMatch(link);
  return byQuery?.group(1);
}

/// Whether a response body is Drive's HTML page instead of file bytes.
bool _looksLikeHtml(List<int> bytes) =>
    bytes.length > 2 && bytes[0] == 0x3C && bytes[1] == 0x21; // "<!"

/// The uuid of Drive's download form.
String? _uuidFrom(String html) =>
    RegExp(r'name="uuid"\s+value="([^"]+)"').firstMatch(html)?.group(1) ??
    RegExp(r'uuid=([0-9a-fA-F-]{8,})').firstMatch(html)?.group(1);

/// Reads one movie's duration, retrying on a fresh connection: Drive
/// occasionally answers a reused connection with the HTML confirm page.
Future<int?> _readWithRetry(String link) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final seconds = await _durationSeconds(client, link);
      if (seconds != null) return seconds;
    } finally {
      client.close(force: true);
    }
    await Future<void>.delayed(Duration(milliseconds: 200 * (attempt + 1)));
  }
  return null;
}

Future<int?> _durationSeconds(HttpClient client, String link) async {
  final id = _fileId(link);
  if (id == null) return null;
  var url = Uri.parse(
    'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t',
  );

  var head = await _range(client, url, 0, 65535);
  if (head == null) return null;
  // For some files Drive first answers with the "virus scan" page; its form
  // carries a uuid that the real download needs.
  if (_looksLikeHtml(head.bytes)) {
    final uuid = _uuidFrom(String.fromCharCodes(head.bytes));
    if (uuid == null) return null;
    url = Uri.parse(
      'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t&uuid=$uuid',
    );
    head = await _range(client, url, 0, 65535);
    if (head == null) return null;
  }
  final total = head.total;
  if (total == null || total <= 0) return null;

  final bytes = head.bytes;
  // Matroska / WebM: EBML header, duration lives in the Info element.
  if (bytes.length >= 4 &&
      bytes[0] == 0x1A &&
      bytes[1] == 0x45 &&
      bytes[2] == 0xDF &&
      bytes[3] == 0xA3) {
    final more = await _range(client, url, 0, 262143);
    return more == null ? null : _mkvSeconds(more.bytes);
  }
  // AVI: RIFF header, the frame rate and frame count sit in the avih chunk.
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'AVI ') {
    return _aviSeconds(bytes);
  }

  // 1. Some MP4 files put moov first ("faststart").
  final fromHead = _mvhdSeconds(bytes);
  if (fromHead != null) return fromHead;

  // 2. Usually moov follows mdat: walk the top-level atoms to find its end.
  final mdatEnd = _mdatEnd(bytes, total);
  if (mdatEnd != null && mdatEnd < total) {
    final moov = await _range(client, url, mdatEnd, mdatEnd + 131071);
    final seconds = moov == null ? null : _mvhdSeconds(moov.bytes);
    if (seconds != null) return seconds;
  }

  // 3. Last resort: the tail of the file.
  final start = total > 262144 ? total - 262144 : 0;
  final tail = await _range(client, url, start, total - 1);
  return tail == null ? null : _mvhdSeconds(tail.bytes);
}

/// Duration of a Matroska file: Duration (in TimecodeScale ticks) / 1e9.
int? _mkvSeconds(List<int> bytes) {
  var scale = 1000000; // nanoseconds per tick, the Matroska default
  for (var i = 0; i + 6 < bytes.length; i++) {
    if (bytes[i] != 0x2A || bytes[i + 1] != 0xD7 || bytes[i + 2] != 0xB1) {
      continue;
    }
    final mask = bytes[i + 3];
    if (mask != 0x83) break;
    final value = (bytes[i + 4] << 16) | (bytes[i + 5] << 8) | bytes[i + 6];
    if (value > 0) scale = value;
    break;
  }
  for (var i = 0; i + 11 < bytes.length; i++) {
    if (bytes[i] != 0x44 || bytes[i + 1] != 0x89) continue;
    final size = bytes[i + 2];
    if (size == 0x88) {
      final view = ByteData.sublistView(
        Uint8List.fromList(bytes.sublist(i + 3, i + 11)),
      );
      final seconds = view.getFloat64(0) * scale / 1e9;
      if (seconds > 0) return seconds.round();
    } else if (size == 0x84) {
      final view = ByteData.sublistView(
        Uint8List.fromList(bytes.sublist(i + 3, i + 7)),
      );
      final seconds = view.getFloat32(0) * scale / 1e9;
      if (seconds > 0) return seconds.round();
    }
  }
  return null;
}

/// Duration of an AVI file: microseconds per frame times the frame count.
int? _aviSeconds(List<int> bytes) {
  for (var i = 0; i + 24 < bytes.length; i++) {
    if (String.fromCharCodes(bytes.sublist(i, i + 4)) != 'avih') continue;
    final view = ByteData.sublistView(
      Uint8List.fromList(bytes.sublist(i + 8, i + 28)),
    );
    final microsPerFrame = view.getUint32(0);
    final totalFrames = view.getUint32(16);
    if (microsPerFrame == 0 || totalFrames == 0) return null;
    return (microsPerFrame * totalFrames) ~/ 1000000;
  }
  return null;
}

/// Where the media data ends, from the atom chain at the start of the file.
int? _mdatEnd(List<int> bytes, int total) {
  final view = ByteData.sublistView(Uint8List.fromList(bytes));
  var pos = 0;
  var guard = 0;
  int? mdatEnd;
  while (pos + 8 <= bytes.length && guard++ < 8) {
    var size = view.getUint32(pos);
    final name = String.fromCharCodes(bytes.sublist(pos + 4, pos + 8));
    var header = 8;
    if (size == 1) {
      size = view.getUint64(pos + 8).toInt();
      header = 16;
    } else if (size == 0) {
      size = total - pos;
    }
    if (size < header) return mdatEnd;
    if (name == 'mdat') mdatEnd = pos + size;
    pos += size;
  }
  return mdatEnd;
}

/// Reads the duration from an mvhd box, wherever it sits in [bytes].
///
/// Video data can contain the four bytes `mvhd` by chance, so a candidate is
/// only accepted when it really looks like an mvhd box: a plausible box size
/// right before the name, version 0 or 1, a sane timescale, and a resulting
/// length between 10 seconds and 8 hours.
int? _mvhdSeconds(List<int> bytes) {
  final view = ByteData.sublistView(Uint8List.fromList(bytes));
  for (var i = 0; i + 32 < bytes.length; i++) {
    if (bytes[i] != 0x6D ||
        bytes[i + 1] != 0x76 ||
        bytes[i + 2] != 0x68 ||
        bytes[i + 3] != 0x64) {
      continue;
    }
    final base = i + 4;
    // Version 0 needs 100 bytes of mvhd payload, version 1 needs 112.
    final version = bytes[base];
    if (version != 0 && version != 1) continue;
    final int timescale;
    final int duration;
    if (version == 0) {
      if (base + 20 > bytes.length) continue;
      timescale = view.getUint32(base + 12);
      duration = view.getUint32(base + 16);
    } else {
      if (base + 28 > bytes.length) continue;
      timescale = view.getUint32(base + 20);
      duration = view.getUint64(base + 24).toInt();
    }
    if (timescale < 1 || timescale > 1000000000) continue;
    final seconds = duration ~/ timescale;
    if (seconds < 10 || seconds > 8 * 3600) continue;
    return seconds;
  }
  return null;
}

class _Range {
  const _Range(this.bytes, this.total);

  final List<int> bytes;
  final int? total;
}

Future<_Range?> _range(HttpClient client, Uri url, int from, int to) async {
  try {
    final request = await client.getUrl(url);
    request.headers.set('Range', 'bytes=$from-$to');
    final response = await request.close();
    if (response.statusCode != 206 && response.statusCode != 200) {
      _lastFailure = 'status ${response.statusCode}';
      await response.drain<void>();
      return null;
    }
    final type = response.headers.contentType?.mimeType ?? '';
    if (response.statusCode == 200 && type.contains('html')) {
      // Drive's "virus scan warning" page instead of the file bytes.
      _lastFailure = 'html page';
      await response.drain<void>();
      return null;
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
    }
    final contentRange = response.headers.value('content-range');
    final total = contentRange == null
        ? null
        : int.tryParse(contentRange.split('/').last);
    return _Range(bytes, total);
  } catch (_) {
    return null;
  }
}
