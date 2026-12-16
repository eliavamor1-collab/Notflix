import 'package:flutter/material.dart';

/// Notflix-inspired color palette.
abstract final class AppColors {
  static const Color red = Color(0xFFE50914);
  static const Color redDark = Color(0xFFB20710);
  static const Color black = Color(0xFF000000);
  static const Color background = Color(0xFF0A0A0A);
  static const Color surface = Color(0xFF141414);
  static const Color surfaceRaised = Color(0xFF1F1F1F);
  static const Color surfaceHigh = Color(0xFF2A2A2A);
  static const Color white = Color(0xFFFFFFFF);
  static const Color text = Color(0xFFF5F5F5);
  static const Color muted = Color(0xFFB3B3B3);
  static const Color mutedDeep = Color(0xFF8C8C8C);
  static const Color border = Color(0x1FFFFFFF);
  static const Color success = Color(0xFF46D369);
  static const Color error = Color(0xFFE50914);
}

/// Shared spacing scale (multiples of 4).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 28;
  static const double xxxl = 40;
  static const double screenPadding = 16;
}

abstract final class AppRadii {
  static const double card = 8;
  static const double button = 6;
  static const double sheet = 20;
  static const double pill = 999;
}

/// Reusable gradients used by the billboard and cards.
abstract final class AppGradients {
  static const LinearGradient billboard = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: <double>[0, 0.35, 0.62, 1],
    colors: <Color>[
      Color(0x33000000),
      Color(0x66000000),
      Color(0xCC0A0A0A),
      AppColors.background,
    ],
  );

  static const LinearGradient cardScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: <double>[0.45, 1],
    colors: <Color>[Colors.transparent, Color(0xE6000000)],
  );

  static const LinearGradient sheetScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Colors.transparent, Color(0xF20A0A0A)],
  );

  static const LinearGradient avatar = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFFE50914), Color(0xFF6D0B10)],
  );
}

/// Text styles that are used across the app.
abstract final class AppTypography {
  static const TextStyle logo = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 30,
    fontWeight: FontWeight.w900,
    color: AppColors.red,
    letterSpacing: -2.2,
    height: 1,
  );

  static const TextStyle billboardTitle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 40,
    fontWeight: FontWeight.w900,
    color: AppColors.white,
    height: 1.02,
    letterSpacing: -1.2,
  );

  static const TextStyle sheetTitle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 27,
    fontWeight: FontWeight.w900,
    color: AppColors.white,
    height: 1.08,
    letterSpacing: -0.6,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 18,
    fontWeight: FontWeight.w800,
    color: AppColors.text,
    letterSpacing: -0.3,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
    height: 1.25,
  );

  static const TextStyle body = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppColors.muted,
    height: 1.55,
  );

  static const TextStyle meta = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.muted,
    height: 1.2,
  );

  static const TextStyle button = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
  );
}

ThemeData buildNotflixDriveTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.red,
    onPrimary: AppColors.white,
    secondary: AppColors.white,
    onSecondary: AppColors.black,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    surfaceContainerHighest: AppColors.surfaceRaised,
    error: AppColors.error,
    onError: AppColors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: 'Roboto',
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.background,
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
  );

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: AppTypography.billboardTitle,
      headlineMedium: AppTypography.sheetTitle,
      titleMedium: AppTypography.sectionTitle,
      bodyMedium: AppTypography.body,
      labelLarge: AppTypography.button,
      labelSmall: AppTypography.meta,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: AppColors.black,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected ? AppColors.white : AppColors.mutedDeep,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.white : AppColors.mutedDeep,
          letterSpacing: 0.1,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.black,
        textStyle: AppTypography.button,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.white,
        textStyle: AppTypography.button,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: AppColors.white),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.surfaceRaised,
      selectedColor: AppColors.white,
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      labelStyle: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppColors.text,
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColors.black,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceRaised,
      hintStyle: const TextStyle(color: AppColors.mutedDeep, fontSize: 14),
      prefixIconColor: AppColors.muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.button),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.button),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.button),
        borderSide: const BorderSide(color: AppColors.mutedDeep, width: 1),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: const TextStyle(
        color: AppColors.white,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: AppColors.red,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.red,
      linearTrackColor: Color(0x33FFFFFF),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: const TextStyle(color: AppColors.white, fontSize: 12),
    ),
  );
}
