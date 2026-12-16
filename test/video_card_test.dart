import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/models/video_item.dart';
import 'package:notflix_drive/widgets/video_card.dart';

void main() {
  testWidgets('holding a card shows the info preview and releasing hides it', (
    tester,
  ) async {
    const video = VideoItem(
      id: 'preview-test',
      title: 'כותר לבדיקה',
      driveLink: 'https://drive.google.com/file/d/abc/view',
      duration: '1:30:00',
      year: 2024,
      category: 'פעולה',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: VideoThumbnailCard(video: video, onTap: () {}),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(VideoThumbnailCard)),
    );
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.text('כותר לבדיקה'), findsOneWidget);
    expect(find.textContaining('2024'), findsOneWidget);

    await gesture.up();
    await tester.pump();

    expect(find.text('כותר לבדיקה'), findsNothing);
  });
}
