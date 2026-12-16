import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/subtitle_service.dart';

void main() {
  group('SubtitleService.decodeSubtitleBytes', () {
    test('decodes UTF-8', () {
      expect(
        SubtitleService.decodeSubtitleBytes(utf8.encode('שלום עולם')),
        'שלום עולם',
      );
    });

    test('decodes UTF-8 with a BOM', () {
      final bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('שלום')];
      expect(SubtitleService.decodeSubtitleBytes(bytes), 'שלום');
    });

    test('falls back to Windows-1255 Hebrew', () {
      // א ב ת in Windows-1255.
      expect(
        SubtitleService.decodeSubtitleBytes(<int>[0xE0, 0xE1, 0xFA]),
        'אבת',
      );
    });

    test('decodes the whole Windows-1255 range', () {
      final bytes = <int>[for (var byte = 0x80; byte <= 0xFF; byte++) byte];
      final decoded = SubtitleService.decodeSubtitleBytes(bytes);
      expect(decoded.length, bytes.length);
      expect(decoded, contains('ש'));
    });
  });

  group('SubtitleService.parseSrt', () {
    test('parses cues, joins lines and strips tags', () {
      const srt =
          '1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>שלום</i>\r\nעולם\r\n\r\n'
          '2\r\n00:00:04,000 --> 00:00:05,250\r\nשורה שנייה\r\n';

      final cues = SubtitleService.parseSrt(srt);

      expect(cues, hasLength(2));
      expect(cues.first.start, const Duration(milliseconds: 1500));
      expect(cues.first.end, const Duration(milliseconds: 3000));
      expect(cues.first.text, 'שלום\nעולם');
      expect(cues.last.text, 'שורה שנייה');
    });

    test('works without an index line', () {
      final cues = SubtitleService.parseSrt(
        '00:00:02,000 --> 00:00:03,000\nבלי מספר תור',
      );
      expect(cues, hasLength(1));
    });

    test('skips malformed blocks and backwards times', () {
      final cues = SubtitleService.parseSrt(
        '1\nnot a time\nhello\n\n'
        '2\n00:00:02,000 --> 00:00:01,000\nbackwards',
      );
      expect(cues, isEmpty);
    });
  });

  test('cuesToJson produces the compact overlay payload', () {
    final cues = <SubtitleCue>[
      const SubtitleCue(
        start: Duration(milliseconds: 1500),
        end: Duration(seconds: 3),
        text: 'שלום "עולם"',
      ),
    ];

    final json = SubtitleService.cuesToJson(cues);

    expect(json, contains('"s":1.5'));
    expect(json, contains('"e":3.0'));
    expect(json, contains('שלום'));
    expect(json, isNot(contains('\u2028')));
  });
}
