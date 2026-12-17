// Rewrites one catalog entry's Drive link, keeping the file clean UTF-8.
//
// Run with: dart run tool/set_drive_link.dart "<title>" "<url>"
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: dart run tool/set_drive_link.dart <title> <url>');
    exitCode = 64;
    return;
  }
  final title = args[0];
  final url = args[1];
  final file = File('content/videos.json');
  final items =
      (jsonDecode(file.readAsStringSync()) as List<dynamic>)
          .cast<Map<String, dynamic>>();

  var changed = 0;
  for (final item in items) {
    if ((item['title'] ?? '').toString() != title) continue;
    item['driveLink'] = url;
    changed++;
  }
  stdout.writeln('updated $changed entries for "$title"');
  if (changed == 0) return;
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(items));
}
