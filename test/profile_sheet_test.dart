import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/models/video_item.dart';
import 'package:notflix_drive/screens/profile_sheet.dart';
import 'package:notflix_drive/services/library_controller.dart';
import 'package:notflix_drive/services/video_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await VideoCatalog.loadVideos();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<LibraryController> pumpSheet(
    WidgetTester tester, {
    VoidCallback? onOpenList,
    ValueChanged<VideoItem>? onOpenVideo,
    VoidCallback? onClearImageCache,
  }) async {
    final library = await LibraryController.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryScope(
            controller: library,
            child: ProfileSheet(
              onOpenList: onOpenList ?? () {},
              onOpenVideo: onOpenVideo ?? (_) {},
              onClearImageCache: onClearImageCache,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return library;
  }

  testWidgets('shows the catalog size and a quiet empty history', (
    tester,
  ) async {
    await pumpSheet(tester);

    expect(find.text('הספרייה שלי'), findsOneWidget);
    expect(find.textContaining('בקטלוג'), findsOneWidget);
    // Nothing watched yet: no section, no clutter.
    expect(find.text('המשך לצפייה'), findsNothing);
    expect(find.textContaining('עוד לא צפית'), findsOneWidget);
  });

  testWidgets('lists recently watched titles and clears them', (tester) async {
    final library = await pumpSheet(tester);
    final video = VideoCatalog.allVideos.first;
    library.markWatched(video.id);
    await tester.pumpAndSettle();

    expect(find.text('המשך לצפייה'), findsOneWidget);
    expect(find.text('נקה היסטוריה'), findsOneWidget);

    await tester.tap(find.text('נקה היסטוריה'));
    await tester.pumpAndSettle();

    expect(find.text('המשך לצפייה'), findsNothing);
    expect(library.recentIds, isEmpty);
  });

  testWidgets('opens My List through the callback', (tester) async {
    var opened = 0;
    await pumpSheet(tester, onOpenList: () => opened++);

    await tester.tap(find.text('הרשימה שלי'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('keeps the profile focused: no duplicate housekeeping actions', (
    tester,
  ) async {
    await pumpSheet(tester);

    // Clearing history and searches lives where those lists are shown.
    expect(find.text('נקה היסטוריית צפייה'), findsNothing);
    expect(find.text('נקה חיפושים אחרונים'), findsNothing);
  });

  testWidgets('shows the version footer', (tester) async {
    await pumpSheet(tester);

    expect(find.textContaining('גירסא'), findsOneWidget);
  });

  testWidgets('shows the signed-in account in the header', (tester) async {
    final library = await pumpSheet(tester);
    library.setAccountName('dana@example.com');
    await tester.pumpAndSettle();

    // The email alone, without a "signed in as" prefix.
    expect(find.text('dana@example.com'), findsOneWidget);
    expect(find.textContaining('מחובר'), findsNothing);
  });

  testWidgets('lays out without overflow on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final library = await pumpSheet(tester);
    for (final video in VideoCatalog.allVideos.take(6)) {
      library.markWatched(video.id);
    }
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
