import 'dart:async';
import 'dart:ui';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_info.dart';
import 'screens/home_screen.dart';
import 'screens/intro_gate.dart';
import 'services/library_controller.dart';
import 'theme/app_theme.dart';

/// True once Firebase came up; analytics is only attached when it did.
bool _firebaseReady = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The catalog now has 100+ remote posters. A slightly larger decode cache
  // prevents re-decoding (and visible hitches) while scrolling long rows.
  imageCache
    ..maximumSize = 800
    ..maximumSizeBytes = 100 * 1024 * 1024;

  await _initFirebase();

  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  await enableImmersiveFullscreen();

  final library = await LibraryController.load();

  runApp(NotflixDriveApp(library: library));
}

/// Brings up Firebase (Analytics + Crashlytics).
///
/// A build without `google-services.json` (tests, desktop) simply runs
/// offline instead of failing to start.
Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp();
    _firebaseReady = true;
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (_) {
    _firebaseReady = false;
  }
}

/// Full-bleed, Notflix-style UI: hide the status bar and the navigation bar.
///
/// `immersiveSticky` lets the system bars appear on an edge swipe and hides
/// them again automatically. Called at startup and whenever the app resumes,
/// because some system dialogs and app switches restore the bars.
Future<void> enableImmersiveFullscreen() async {
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
}

class NotflixDriveApp extends StatefulWidget {
  const NotflixDriveApp({super.key, required this.library});

  final LibraryController library;

  @override
  State<NotflixDriveApp> createState() => _NotflixDriveAppState();
}

class _NotflixDriveAppState extends State<NotflixDriveApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(enableImmersiveFullscreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    return LibraryScope(
      controller: widget.library,
      child: MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildNotflixDriveTheme(),
        locale: const Locale('he', 'IL'),
        supportedLocales: const <Locale>[
          Locale('he', 'IL'),
          Locale('en', 'US'),
        ],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        scrollBehavior: const _AppScrollBehavior(),
        navigatorObservers: _firebaseReady
            ? <NavigatorObserver>[
                FirebaseAnalyticsObserver(
                  analytics: FirebaseAnalytics.instance,
                ),
              ]
            : const <NavigatorObserver>[],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const IntroGate(child: HomeScreen()),
      ),
    );
  }
}

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
