import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/models/video_item.dart';

void main() {
  test('recognizes compact Hebrew episode notation', () {
    const video = VideoItem(
      id: 'x',
      title: 'חברים ע1פ5',
      driveLink: 'https://drive.google.com/file/d/abc/view',
    );

    expect(video.episodeLabel, 'פרק 5');
    expect(video.displayTitle, 'חברים');
  });

  test('recognizes "עונה 2 פ 7"', () {
    const video = VideoItem(
      id: 'x',
      title: 'פאודה עונה 2 פ 7',
      driveLink: 'https://drive.google.com/file/d/abc/view',
    );

    expect(video.episodeLabel, 'פרק 7');
    expect(video.displayTitle, 'פאודה');
  });

  test('leaves plain movie titles alone', () {
    const movie = VideoItem(
      id: 'y',
      title: 'Spider-Man: Homecoming',
      driveLink: 'https://drive.google.com/file/d/abc/view',
    );

    expect(movie.episodeLabel, isNull);
    expect(movie.displayTitle, 'Spider-Man: Homecoming');
  });
}
