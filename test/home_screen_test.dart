import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/main.dart';
import 'package:notflix_drive/services/library_controller.dart';
import 'package:notflix_drive/widgets/notflix_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // The loading skeleton intentionally runs a repeating shimmer, so a plain
  // pumpAndSettle can never settle while it is visible. Loading the catalog
  // takes one real-async round per awaited asset, hence the loop.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await settle(tester);
    // The launch sequence (intro + sign-in) has no video platform in tests,
    // so it falls through to the sign-in screen; sign in to reach the app.
    final continueButton = find.text('המשך');
    for (var i = 0; i < 10 && continueButton.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 8000));
    }
    if (continueButton.evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'test@example.com');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pump();
    }
    await settle(tester);
  }

  testWidgets('renders the catalog and opens a title sheet', (tester) async {
    final library = await LibraryController.load();

    await tester.pumpWidget(NotflixApp(library: library));
    await pumpApp(tester);

    expect(find.byType(NotflixMark), findsWidgets);
    expect(find.text('מבחר מהקטלוג'), findsOneWidget);

    await tester.tap(find.text('מידע נוסף'));
    await tester.pumpAndSettle();

    expect(find.text('שיתוף'), findsOneWidget);
  });

  testWidgets('search filters the catalog', (tester) async {
    final library = await LibraryController.load();

    await tester.pumpWidget(NotflixApp(library: library));
    await pumpApp(tester);

    await tester.tap(find.text('חיפוש').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Emoji');
    await tester.pumpAndSettle();

    expect(find.textContaining('עבור "Emoji"'), findsOneWidget);
    expect(find.text('Emoji'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'כותרתלאקיימתבכלל');
    await tester.pumpAndSettle();
    expect(find.textContaining('לא נמצאו תוצאות'), findsOneWidget);
  });

  testWidgets('lays out without overflow on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final library = await LibraryController.load();

    await tester.pumpWidget(NotflixApp(library: library));
    await pumpApp(tester);

    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -620));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('הרשימה שלי').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
