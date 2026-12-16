import 'package:flutter/material.dart';

import '../app_info.dart';

/// The Notflix word mark as artwork (`assets/notflix_Logo.png`).
///
/// The PNG carries the brand, so the whole UI shows the same mark: header,
/// sign-in screen and profile sheet.
class NotflixMark extends StatelessWidget {
  const NotflixMark({super.key, this.height = 24});

  /// Rendered height of the word mark.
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
