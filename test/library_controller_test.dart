import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/library_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('toggles favorites and persists them', () async {
    final library = await LibraryController.load();

    expect(library.isFavorite('1'), isFalse);
    expect(library.toggleFavorite('1'), isTrue);
    expect(library.isFavorite('1'), isTrue);
    expect(library.favoriteIds, <String>['1']);

    final reloaded = await LibraryController.load();
    expect(reloaded.isFavorite('1'), isTrue);
  });

  test('removes a favorite when toggled twice', () async {
    final library = await LibraryController.load();

    library.toggleFavorite('1');
    expect(library.toggleFavorite('1'), isFalse);
    expect(library.isFavorite('1'), isFalse);
  });

  test('keeps recent titles newest first without duplicates', () async {
    final library = await LibraryController.load();

    library
      ..markWatched('1')
      ..markWatched('2')
      ..markWatched('1');

    expect(library.recentIds, <String>['1', '2']);
    expect(library.hasRecent, isTrue);

    library.removeRecent('1');
    expect(library.recentIds, <String>['2']);

    library.clearRecent();
    expect(library.recentIds, isEmpty);
  });

  test('caps the recent list at 20 entries', () async {
    final library = await LibraryController.load();

    for (var index = 0; index < 25; index++) {
      library.markWatched('$index');
    }

    expect(library.recentIds.length, 20);
    expect(library.recentIds.first, '24');
    expect(library.recentIds.last, '5');
  });
}
