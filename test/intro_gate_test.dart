import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/library_controller.dart';
import 'package:notflix_drive/screens/intro_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<LibraryController> pumpGate(WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final library = await LibraryController.load();
    await tester.pumpWidget(
      LibraryScope(
        controller: library,
        child: const MaterialApp(
          home: IntroGate(
            child: Scaffold(body: Center(child: Text('בית'))),
          ),
        ),
      ),
    );
    // The video platform is missing in tests, so the gate must fall through
    // to the sign-in stage on its own.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    return library;
  }

  testWidgets('falls back to the sign-in screen when video cannot play', (
    tester,
  ) async {
    await pumpGate(tester);

    expect(find.text('המשך'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('בית'), findsNothing);
  });

  testWidgets('rejects an empty or malformed identifier', (tester) async {
    await pumpGate(tester);

    await tester.tap(find.text('המשך'));
    await tester.pump();
    expect(find.text('יש להזין אימייל או מספר נייד.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('המשך'));
    await tester.pump();
    expect(find.text('יש להזין אימייל או מספר נייד תקין.'), findsOneWidget);
    expect(find.text('בית'), findsNothing);
  });

  testWidgets('a valid identifier opens the app and is remembered', (
    tester,
  ) async {
    final library = await pumpGate(tester);

    await tester.enterText(find.byType(TextField), 'dana@example.com');
    await tester.tap(find.text('המשך'));
    await tester.pumpAndSettle();

    expect(find.text('בית'), findsOneWidget);
    expect(library.accountName, 'dana@example.com');
  });

  testWidgets('switching to a new account changes the button', (tester) async {
    await pumpGate(tester);

    await tester.tap(find.text('או לפתוח חשבון חדש.').last);
    await tester.pump();

    expect(find.text('פתיחת חשבון חדש'), findsWidgets);
    expect(find.text('צור חשבון'), findsOneWidget);
  });

  testWidgets('a saved account skips the sign-in screen', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'library.account.v1': 'dana@example.com',
    });
    await pumpGate(tester);

    expect(find.text('בית'), findsOneWidget);
    expect(find.text('המשך'), findsNothing);
  });

  testWidgets('tapping the intro skips straight to sign-in', (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final library = await LibraryController.load();
    await tester.pumpWidget(
      LibraryScope(
        controller: library,
        child: const MaterialApp(
          home: IntroGate(
            child: Scaffold(body: Center(child: Text('בית'))),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tapAt(const Offset(200, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('המשך'), findsOneWidget);
  });
}
