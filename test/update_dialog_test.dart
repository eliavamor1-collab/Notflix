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

  testWidgets('shows the versions, the notes and a single way forward', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(update: update, onUpdate: () => tapped++),
        ),
      ),
    );

    expect(find.text('יצא עדכון חדש'), findsOneWidget);
    expect(find.text('גרסה 3.4.0 מוכנה להתקנה'), findsOneWidget);
    expect(find.text('מותקן אצלך: 3.3.0'), findsOneWidget);
    expect(find.text('תיקוני באגים'), findsOneWidget);
    expect(find.text('אי אפשר להמשיך לאפליקציה בלי לעדכן'), findsOneWidget);

    await tester.tap(find.text('עדכן עכשיו'));
    expect(tapped, 1);
  });

  testWidgets('cannot be dismissed with back', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(update: update, onUpdate: () {}),
        ),
      ),
    );

    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pump();

    expect(find.text('יצא עדכון חדש'), findsOneWidget);
  });
}
