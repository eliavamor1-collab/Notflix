import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_info.dart';
import 'screens/home_screen.dart';
import 'screens/intro_gate.dart';
import 'services/library_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The catalog now has 100+ remote posters. A slightly larger decode cache
  // prevents re-decoding (and visible hitches) while scrolling long rows.
  imageCache
    ..maximumSize = 800
    ..maximumSizeBytes = 100 * 1024 * 1024;

  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  await enableImmersiveFullscreen();

  final library = await LibraryController.load();

  runApp(NotflixDriveApp(library: library));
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
