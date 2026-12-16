import 'package:flutter/widgets.dart';

/// Motion tokens shared across the app, in the Notflix spirit: quick feedback,
/// softer transitions. Durations collapse to zero when the platform asks for
/// reduced motion (`MediaQuery.disableAnimations`).
abstract final class AppMotion {
  /// Fast feedback, e.g. hover/press scale.
  static const Duration fast = Duration(milliseconds: 180);

  /// Standard transition, e.g. tab switches and header fade.
  static const Duration medium = Duration(milliseconds: 220);

  /// Long, cinematic move such as the billboard cross-fade.
  static const Duration slow = Duration(milliseconds: 400);

  /// Notflix-style card expand delay before metadata appears.
  static const Duration previewDelay = Duration(milliseconds: 400);

  /// [duration] unless the user disabled animations.
  static Duration of(BuildContext context, Duration duration) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }
}
