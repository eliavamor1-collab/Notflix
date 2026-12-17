import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/update_service.dart';
import 'package:notflix_drive/widgets/update_dialog.dart';

void main() {
  const update = UpdateInfo(
    latestVersion: '3.4.0',
    installedVersion: '3.3.0',
    downloadUrl: 'https://example.com/app.apk',
    notes: 'תיקוני באגים',
  );

  Future<void> pumpDialog(WidgetTester tester, UpdateInfo info) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UpdateDialog(update: info)),
      ),
    );
  }

  testWidgets('shows the versions and the notes', (tester) async {
    await pumpDialog(tester, update);

    expect(find.text('יצא עדכון חדש'), findsOneWidget);
    expect(find.text('גרסה 3.4.0 מוכנה להתקנה'), findsOneWidget);
    expect(find.text('מותקן אצלך: 3.3.0'), findsOneWidget);
    expect(find.text('תיקוני באגים'), findsOneWidget);
    expect(find.text('אי אפשר להמשיך לאפליקציה בלי לעדכן'), findsOneWidget);
  });

  testWidgets('with an APK it starts downloading instead of opening a page', (
    tester,
  ) async {
    await pumpDialog(tester, update);

    await tester.tap(find.text('עדכן עכשיו'));
    await tester.pump();

    expect(find.text('עדכן עכשיו'), findsNothing);
  });

  testWidgets('cannot be dismissed with back', (tester) async {
    await pumpDialog(tester, update);

    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pump();

    expect(find.text('יצא עדכון חדש'), findsOneWidget);
  });
}
