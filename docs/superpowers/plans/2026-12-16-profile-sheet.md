# שדרוג מסך הפרופיל ("הספרייה שלי")

**Goal:** להחליף את גיליון הפרופיל הדל בגיליון מלא: סטטיסטיקות חיות, "המשך לצפייה", פעולות ניהול והגדרות, ומקטע אודות - ב-RTL, בלי גלישה במסכים קטנים.

**Architecture:** וידג'ט עצמאי `ProfileSheet` (Stateful) ב-`lib/screens/profile_sheet.dart`, שנפתח מגיליון תחתון ב-`home_screen.dart`. הוא קורא מ-`LibraryController` (ChangeNotifier) דרך `ListenableBuilder`, ומהקטלוג דרך `VideoCatalog.findById`. אין שינוי במודלים או באחסון.

**Tech Stack:** Flutter, Material 3, SharedPreferences (קיים), widgets קיימים: `ProfileAvatar`, `NotflixLogo`, `CatalogArtwork`, `EpisodeBadge`.

**Spec:** השיחה: "תשדרג ותתקן את כל הקטע של הפרופיל שלי" + ההצעה שאושרה.

## Global Constraints

- עברית/RTL, `EdgeInsetsDirectional` בלבד.
- אין תמונות מקומיות: כרזות רק דרך `CatalogArtwork` (TMDB).
- אפס גלישות (overflow) גם ב-320x640.
- הבדיקות הקיימות (37) ממשיכות לעבור; `flutter analyze` נקי.

## Review Focus

- פריט ב"נצפה לאחרונה" שנמחק מהקטלוג (id לא קיים) - חייב להידלג בשקט.
- רשימת "המשך לצפייה" ארוכה (עד 20) - נגללת אופקית, לא שוברת את הגיליון.
- תיאור ריק בפריטים מוצגים - אין מקום ריק.
- גיליון נפתח על מסך נמוך (landscape) - גולל אנכית.
- מדיה קצרה מאוד בשם (כותרת אחת) - סטטיסטיקות ביחיד/רבים נכון.

---

### Task 1: ProfileSheet - שלד, סטטיסטיקות ו"המשך לצפייה"

**Files:**
- Create: `lib/screens/profile_sheet.dart`
- Create: `test/profile_sheet_test.dart`

**Interfaces:**
- Produces: `class ProfileSheet extends StatefulWidget` עם `const ProfileSheet({super.key, required this.onOpenList, required this.onOpenVideo, this.onClearImageCache})`.
  - `onOpenList`: `VoidCallback`
  - `onOpenVideo`: `ValueChanged<VideoItem>`
  - `onClearImageCache`: `VoidCallback?`

- [ ] **Step 1: Write the failing test**

`test/profile_sheet_test.dart`:

```dart
void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<LibraryController> pump(WidgetTester tester, {VoidCallback? onOpenList}) async {
    final library = await LibraryController.load();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ProfileSheet(onOpenList: onOpenList ?? () {}, onOpenVideo: (_) {})),
    ));
    return library;
  }

  testWidgets('shows the catalog and library counts', (tester) async {
    await pump(tester);
    expect(find.textContaining('כותרים'), findsWidgets);
    expect(find.text('המשך לצפייה'), findsNothing); // empty state stays quiet
  });
}
```

Note: `ProfileSheet` reads the library from `LibraryScope`, so the test wraps it in `LibraryScope(controller: library, child: ...)`.

- [ ] **Step 2: Run test to verify it fails** - `flutter test test/profile_sheet_test.dart` → cannot find `ProfileSheet`.
- [ ] **Step 3: Implement** the sheet: header (avatar 56, "הספרייה שלי", `notflix-drive`, logo), a stats row of pills (`N כותרים בקטלוג`, `N ברשימה`, `N נצפו לאחרונה`), and a "המשך לצפייה" section that lists up to 8 `LibraryScope.of(context).recentIds` resolved via `VideoCatalog.findById` (skip nulls), each a 92px poster with an episode badge, tap → `onOpenVideo`.
- [ ] **Step 4: Run** `flutter test test/profile_sheet_test.dart` → PASS.
- [ ] **Step 5: Commit** - skipped: this workspace is not committed (user instruction from earlier).

### Task 2: פעולות ומקטע אודות

**Files:** Modify `lib/screens/profile_sheet.dart`, `test/profile_sheet_test.dart`.

**Interfaces:**
- Consumes: `LibraryController.clearRecent`, `clearSearches`, `recentSearches`, `favoriteIds`.

- [ ] **Step 1: Failing tests**: tapping `הרשימה שלי` calls `onOpenList`; tapping `נקה היסטוריה` empties the recent section; `נקה חיפושים` disabled when empty.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** an actions list: `הרשימה שלי` (subtitle: `N כותרים שמורים`), `נקה היסטוריית צפייה`, `נקה חיפושים אחרונים`, `נקה מטמון תמונות` (only when `onClearImageCache != null`), and a footer `גרסה $appVersion · N כותרים`.
- [ ] **Step 4: Run** → PASS.

### Task 3: חיבור למסך הבית והחלפת הגיליון הישן

**Files:** Modify `lib/screens/home_screen.dart`.

- [ ] **Step 1:** `_showProfileSheet` פותח `ProfileSheet` עם `onOpenList: () => _selectTab(2)`, `onOpenVideo: _openDetails`, `onClearImageCache: ...` (הלוגיקה הקיימת).
- [ ] **Step 2:** `flutter test` → כל הבדיקות עוברות.
- [ ] **Step 3:** `flutter build apk --release` והתקנה על המכשיר; בדיקה ויזואלית של הגיליון.

## Self-review

- כיסוי: סטטיסטיקות (1), המשך לצפייה (1), פעולות (2), אודות (2), חיבור (3).
- אין שמות או חתימות סותרות בין המשימות.
