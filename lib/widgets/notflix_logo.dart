import 'package:flutter/material.dart';

import '../app_info.dart';
import '../theme/app_theme.dart';

/// Stylised Notflix word mark used in the header.
class NotflixLogo extends StatelessWidget {
  const NotflixLogo({super.key, this.fontSize = 26, this.letterSpacing});

  final double fontSize;

  /// Overrides the tight default tracking of the word mark.
  final double? letterSpacing;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: appName,
      header: true,
      child: Text(
        'NOTFLIX',
        style: AppTypography.logo.copyWith(
          fontSize: fontSize,
          letterSpacing: letterSpacing,
          shadows: <Shadow>[
            Shadow(
              color: AppColors.red.withValues(alpha: 0.45),
              blurRadius: 18,
            ),
          ],
        ),
      ),
    );
  }
}

/// The Notflix word mark as artwork (`assets/notflix_Logo.png`).
///
/// Used where the mark is decorative: the sign-in screen, the profile sheet.
/// The home header keeps the styled [NotflixLogo] text.
class NotflixMark extends StatelessWidget {
  const NotflixMark({super.key, this.height = 24});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: appName,
      image: true,
      child: Image.asset(
        'assets/notflix_Logo.png',
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// Circular glassy profile avatar, matching the Notflix header style.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    this.size = 30,
    this.onTap,
    this.photoUrl = '',
  });

  final double size;
  final VoidCallback? onTap;

  /// Google account picture; the generic person icon shows when it is empty
  /// or fails to load.
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final hasPhoto =
        photoUrl.isNotEmpty && (Uri.tryParse(photoUrl)?.hasScheme ?? false);
    return Semantics(
      button: onTap != null,
      label: 'פרופיל',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasPhoto
              ? Image.network(
                  photoUrl,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Icon(
                    Icons.person_rounded,
                    size: size * 0.55,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  Icons.person_rounded,
                  size: size * 0.55,
                  color: Colors.white,
                ),
        ),
      ),
    );
  }
}
